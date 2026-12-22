-- Где течёт вода: кромка берега, стыки лент, каскад. Запуск: luau tests/water.luau
-- Сам клиентский скрипт проверяет python3 tests/preview/render.py water
local Config = require("../src/shared/Config")
local Geo = require("../src/shared/MapGeo").new(Config)
local Rules = require("../src/shared/WaterRules")
local Map = Config.Map

local list = Rules.river(Geo, Map, 18)
assert(#list % 2 == 1 and #list > 15 and #list < 30, "точек реки: " .. #list)
assert(list[1].z < -Map.HalfZ and list[#list].z > Map.HalfZ, "река короче поля")
for i, p in ipairs(list) do
	assert(p.left < p.x and p.x < p.right and math.abs(p.width - (p.right - p.left)) < 1e-6, "кромки перепутаны")
	if i > 2 and i < #list - 1 then
		assert(p.width > 26 and p.width < 38, "ширина воды " .. p.width)
		-- кромка там, где земля выходит из воды
		for _, x in ipairs({ p.left, p.right }) do
			local h = Geo.heightAt(x, p.z)
			assert(math.abs(h - Map.WaterLevel) < 1.6, string.format("кромка мимо берега: z %.0f, высота %.1f", p.z, h))
		end
	end
end
-- между точками кривая ленты (кубическая, с наклоном из slope) не уходит с кромки
for _, key in ipairs({ "left", "right" }) do
	for i = 2, #list - 2 do
		local a, b = list[i], list[i + 1]
		local dz = b.z - a.z
		local sa, sb = Rules.slope(list, i, key, 1) * dz, Rules.slope(list, i + 1, key, 1) * dz
		for t = 0.25, 0.75, 0.25 do
			local x = (2 * t ^ 3 - 3 * t ^ 2 + 1) * a[key] + (t ^ 3 - 2 * t ^ 2 + t) * sa + (3 * t ^ 2 - 2 * t ^ 3) * b[key] + (t ^ 3 - t ^ 2) * sb
			local h = Geo.heightAt(x, a.z + dz * t)
			assert(math.abs(h - Map.WaterLevel) < 2.4, string.format("пена ушла с кромки: z %.0f, высота %.1f", a.z + dz * t, h))
		end
	end
end

local fall = Rules.cascade(Geo, Map, 26)
for i = 2, #fall do
	assert(fall[i].z > fall[i - 1].z and fall[i].y < fall[i - 1].y, "каскад течёт вверх")
end
assert(fall[1].y > 12 and fall[#fall].y < 2, "высота каскада")

local back = Rules.decode(Rules.encode({ { z = -240, left = -160.94, right = -87.2, leftBank = false, rightBank = true }, { z = 0, left = -151, right = -82, leftBank = true, rightBank = true } }))
assert(#back == 2 and back[1].left == -160.9 and back[1].width == 73.7 and not back[1].leftBank and back[1].rightBank and back[2].leftBank, "строка реки лобби")
print(string.format("вода: река %d точек, ширина в середине %.0f, каскад %.0f стадов", #list, list[#list // 2].width, fall[1].y - fall[#fall].y))
