-- Арены кэмпов: ровные, сухие и одинаково удобные у обеих сторон. Запуск: luau tests/arenas.luau
local Config = require("../src/shared/Config")
local Geo = require("../src/shared/MapGeo").new(Config)

for _, c in ipairs(Config.Creeps.camps) do
	local row = {}
	for i, s in ipairs({ -1, 1 }) do
		local lo, hi, steep, n = math.huge, -math.huge, 0, 0
		for dx = -12, 12, 2 do
			for dz = -12, 12, 2 do
				if dx * dx + dz * dz <= 144 then
					local x, z = s * c.x + dx, c.z + dz
					local h = Geo.heightAt(x, z)
					local gx, gz = Geo.heightAt(x + 1, z) - Geo.heightAt(x - 1, z), Geo.heightAt(x, z + 1) - Geo.heightAt(x, z - 1)
					lo, hi, n = math.min(lo, h), math.max(hi, h), n + 1
					if gx * gx + gz * gz > 1.4 ^ 2 or Geo.isWet(x, z) then
						steep += 1
					end
				end
			end
		end
		row[i] = string.format("перепад %.1f, круто %d%%", hi - lo, steep / n * 100)
		assert(steep / n <= 0.1, "кэмп " .. c.level .. " сторона " .. i .. ": " .. row[i])
	end
	print(c.level, row[1], row[2])
	-- обрыв вокруг арены не запирает её: с дороги или из леса есть хотя бы половина пологих подходов
	for _, s in ipairs({ -1, 1 }) do
		local open = 0
		for a = 0, 15 do
			local ux, uz = math.cos(a * math.pi / 8), math.sin(a * math.pi / 8)
			local ok = true
			for d = 12, 34, 2 do
				local x, z = s * c.x + ux * d, c.z + uz * d
				if math.abs(Geo.walkHeight(x + ux, z + uz) - Geo.walkHeight(x - ux, z - uz)) / 2 > 1.2 then
					ok = false
				end
			end
			open += ok and 1 or 0
		end
		assert(open >= 6, "кэмп " .. c.level .. ": подходов " .. open .. " из 16")
	end
end
-- холмы зеркальны: дальше от реки высота арен у сторон одна
for _, c in ipairs(Config.Creeps.camps) do
	assert(not Config.Map.EvenHills or math.abs(c.x) < 80 or math.abs(Geo.heightAt(c.x, c.z) - Geo.heightAt(-c.x, c.z)) < 0.5, "кэмп " .. c.level .. ": у сторон разная высота")
end
print("арены: ровные и одинаковые у обеих сторон")
