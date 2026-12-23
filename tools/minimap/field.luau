-- Данные для make_field.py: H — высоты через 2 стада, L — дороги, R — река, C — лагеря
local Config = require("../../src/shared/Config")
local Geo = require("../../src/shared/MapGeo").new(Config)
local Map = Config.Map
for z = -Map.HalfZ, Map.HalfZ, 2 do
	local row = {}
	for x = -Map.HalfX, Map.HalfX, 2 do
		table.insert(row, string.format("%.1f", Geo.heightAt(x, z)))
	end
	print("H\t" .. table.concat(row, ","))
end
for lane = 1, 3 do
	local g = Map.GateX[lane]
	for x = -g, g, 4 do
		print("L", lane, x, Geo.laneZ(lane, x))
	end
	print("L", lane, g, Geo.laneZ(lane, g))
end
for z = -Map.HalfZ, Map.HalfZ, 5 do
	print("R", Geo.riverX(z), z)
end
for _, c in ipairs(Config.Creeps.camps) do
	print("C", c.kind, c.level, c.x, c.z)
end
