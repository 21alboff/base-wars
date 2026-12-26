-- Проверка мостов без Studio: luau tests/bridges.luau
-- Для каждого конца каждого моста считает съезд так же, как Roads.lua (Geo.bridgeRamps), и воду так же,
-- как TerrainGen (Geo.isWet по клеткам рельефа), и проверяет:
-- 1. конец съезда лежит на сухой земле выше воды по всей ширине съезда;
-- 2. верх съезда нигде не опускается к воде;
-- 3. последний кусок уходит в землю, а не висит над ней.
local Config = require("../src/shared/Config")
local Geo = require("../src/shared/MapGeo").new(Config)
local Map = Config.Map

local failed = 0
local function check(ok, text)
	if not ok then
		failed += 1
		print("ОШИБКА: " .. text)
	end
end

local width = Geo.bridgeWidth()
for lane = 1, 3 do
	local r = Geo.bridgeRamps(lane, width)
	for _, e in ipairs({ -1, 1 }) do
		local name = string.format("линия %d (z=%d), %s конец", lane, r.z0, e < 0 and "западный" or "восточный")
		local L = r.reach[e]
		local xEnd = r.rx + e * (r.half + L)
		-- 1. под концом съезда и чуть дальше — сухая земля
		for dx = -2, 3 do
			local x = xEnd + e * dx
			for zz = -width / 2, width / 2, 1 do
				local z = r.z0 + zz
				check(not Geo.isWet(x, z), string.format("%s: вода у конца съезда x=%.1f z=%.1f", name, x, z))
				check(
					Geo.heightAt(x, z) >= Map.WaterLevel + 1,
					string.format("%s: земля у конца съезда x=%.1f ниже воды (%.2f)", name, x, Geo.heightAt(x, z))
				)
			end
		end
		-- 2. верх съезда выше воды на всём протяжении
		local low = math.huge
		for a = 0, L, 0.25 do
			low = math.min(low, r.walkAt(e * (r.half + a)))
		end
		check(low >= Map.WaterLevel + 1, string.format("%s: верх съезда опускается до %.2f", name, low))
		-- 3. конец съезда в земле
		local tip = r.walkAt(e * (r.half + L)) - 1.5
		check(tip < Geo.heightAt(xEnd, r.z0), string.format("%s: конец съезда висит над землёй", name))
		print(string.format("%s: съезд %.1f стада до x=%.1f, берег через %d, низ верха %.2f", name, L, xEnd, r.bank[e], low))
	end
end

-- 5. Высота ходьбы считает настилом только саму полосу моста: сбоку от неё — настоящая земля
for lane = 1, 3 do
	local r = Geo.bridgeRamps(lane, width)
	for xl = -r.half, r.half, 1 do
		for off = 0, 16, 0.5 do
			for _, sd in ipairs({ -1, 1 }) do
				local x, z = r.rx + xl, r.z0 + sd * off
				local w, g = Geo.walkHeight(x, z), Geo.heightAt(x, z)
				if off < width / 2 then
					check(w >= r.deckY - 0.01, string.format("линия %d: на настиле x=%.0f сбоку %.1f высота %.2f", lane, x, off, w))
				else
					check(w <= g + 0.01, string.format("линия %d: сбоку от моста x=%.0f смещение %.1f высота настила %.2f над землёй %.2f", lane, x, off, w, g))
				end
			end
		end
	end
end

-- 4. Вода не стоит на дорогах нигде, кроме русла под настилом
for lane = 1, 3 do
	local r = Geo.bridgeRamps(lane, width)
	for x = -Map.HalfX, Map.HalfX, 1 do
		if math.abs(x - r.rx) > r.half then
			check(not Geo.isWet(x, r.z0), string.format("линия %d: вода на дороге x=%d", lane, x))
		end
	end
end

-- 4. гигант не задевает фонари, знамёна и указатели. Попугай занимает 6,2 в каждую сторону, столб ещё 1.
-- Прогон 40 боёв (гигант в каждой волне) показал: к врагам и башням он сходит с дороги до 6 стадов, а рядом с внешней
-- башней до 8. Вплотную к самой башне (75..97) дальше, поэтому там столбов нет совсем
local POST = 6.2 + 1
local NEED = POST + 6
local lamps = Geo.lamps()
check(#lamps == 29, "фонарей должно быть 29, а их " .. #lamps)
local function near(l, x0, z0, x1, z1, need, text)
	local dx, dz = x1 - x0, z1 - z0
	local t = math.clamp(((l.x - x0) * dx + (l.z - z0) * dz) / (dx * dx + dz * dz), 0, 1)
	local d = math.sqrt((l.x - x0 - dx * t) ^ 2 + (l.z - z0 - dz * t) ^ 2)
	check(d >= need, string.format("фонарь (%.0f, %.0f) в %.1f от %s, нужно %.1f", l.x, l.z, d, text, need))
end
for _, l in ipairs(lamps) do
	for lane = 1, 3 do
		local gx, gz = Map.GateX[lane], Map.GateZ[lane]
		local tower = math.abs(math.abs(l.x) - Map.OuterTowerX) < 20
		for x = -gx, gx - 2, 2 do
			near(l, x, Geo.laneZ(lane, x), x + 2, Geo.laneZ(lane, x + 2), tower and POST + 8 or NEED, "дороги")
		end
		check(math.abs(math.abs(l.x) - Map.OuterTowerX) >= 11, string.format("фонарь (%.0f, %.0f) у самой башни", l.x, l.z))
		-- нормаль грани ворот наружу и две башни по сторонам, как в BattleSim
		for _, f in ipairs({ -1, 1 }) do
			local nx, nz = -0.5, lane == 1 and -math.sin(math.rad(60)) or math.sin(math.rad(60))
			if lane == 2 then
				nx, nz = -1, 0
			end
			nx *= f
			for _, e in ipairs({ -1, 1 }) do
				local tx = f * gx + nx * Map.GateTowerOut - nz * e * Map.GateTowerSide
				local tz = gz + nz * Map.GateTowerOut + nx * e * Map.GateTowerSide
				local x = f * gx
				while (x - tx) ^ 2 + (Geo.laneZ(lane, x) - tz) ^ 2 < Map.Sight ^ 2 do
					x -= f
				end
				local z = Geo.laneZ(lane, x)
				-- останавливается у стены башни: последние 9 стадов не проходит
				local dx, dz = tx - x, tz - z
				local k = 1 - 9 / math.sqrt(dx * dx + dz * dz)
				near(l, x, z, x + dx * k, z + dz * k, POST, "пути к привратной башне")
			end
		end
	end
end

for _, l in ipairs(Geo.roadSigns()) do
	local d, lane = Geo.laneDist(l.x, l.z)
	check(d >= NEED, string.format("%s (%.0f, %.0f) в %.1f от дороги %d, нужно %.1f", l.kind, l.x, l.z, d, lane, NEED))
	check(math.abs(math.abs(l.x) - Map.OuterTowerX) >= 11, string.format("%s (%.0f, %.0f) у самой башни", l.kind, l.x, l.z))
end

if failed == 0 then
	print("мосты: всё в порядке")
else
	print(string.format("мосты: ошибок %d", failed))
	os.exit(1)
end
