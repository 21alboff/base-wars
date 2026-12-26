-- Жители лобби: маршруты, места и стирка. Запуск: luau tests/lobbyfolk.luau
local R = require("../src/shared/LobbyFolkRules")
local function dist(x, z, a, b)
	return math.sqrt((x - a) ^ 2 + (z - b) ^ 2)
end
-- места, где житель мешал бы: круги боя, чаша фонтана, кадки, гоблин с заданиями, стол, огры у кассы
local keep = { { 0, 0, 23.5, "фонтан" }, { R.TABLE.x, R.TABLE.z, R.TABLE.r + 1, "стол" }, { 59.5, 21, 4, "огр" }, { 59.5, -21, 4, "огр" } }
for _, p in ipairs({ { -10, -30 }, { 10, -30 }, { -10, 30 }, { 10, 30 } }) do
	table.insert(keep, { p[1], p[2], 3.3, "фонарь" }) -- основание почти 4 в ширину и плечи жителя
end
table.insert(keep, { 50.8, -11.8, 5.6, "сокровища у кассы" }) -- габарит 7,2 на 5,4 и плечи мельника
for _, deg in ipairs({ -54, -30, 30, 54 }) do
	local a = math.rad(deg)
	table.insert(keep, { math.cos(a) * 58, math.sin(a) * 58, 8, "круг боя" })
end
table.insert(keep, { math.cos(math.rad(134)) * 68.5, math.sin(math.rad(134)) * 68.5, 12, "учебный портал" })
for _, p in ipairs({ { -92, 60, 5.2 }, { 92, 60, 5.2 }, { 116, 61, 5.2 }, { -116, 61, 5.2 }, { 20, 50, 6 } }) do
	local a = math.rad(p[1])
	table.insert(keep, { math.cos(a) * p[2], math.sin(a) * p[2], p[3], p[1] == 20 and "гоблин с заданиями" or "кадка" })
end
local function free(who, x, z)
	assert(math.sqrt(x * x + z * z) < 66, who .. " ушёл с площади")
	for _, k in ipairs(keep) do
		assert(dist(x, z, k[1], k[2]) >= k[3], string.format("%s мешает: %s (%.1f, %.1f)", who, k[4], x, z))
	end
end
for who in pairs(R.Stand) do
	local x, z = R.stand(who)
	free(who, x, z)
end
local dt = 0.05
for who, route in pairs(R.Routes) do
	local px, pz = R.walk(who, 0)
	local stops, steps = {}, 0
	for i = 1, route.time * 1.2 / dt do
		local x, z, yaw, moving, act, t = R.walk(who, i * dt)
		assert(x == x and z == z and yaw == yaw and t >= 0, "не число")
		assert(dist(x, z, px, pz) <= route.speed * dt * 1.05 + 1e-6, who .. " прыгнул")
		free(who, x, z)
		if act then
			stops[act] = true
			assert(not moving)
		end
		steps += moving and 1 or 0
		px, pz = x, z
	end
	assert(next(stops) and steps > 0, who .. " не гуляет")
end
-- жители не проходят друг сквозь друга: стоящие и чужие маршруты
for who, route in pairs(R.Routes) do
	for t = 0, route.time, 0.1 do
		local x, z = R.walk(who, t)
		for other in pairs(R.Stand) do
			local a, b = R.stand(other)
			assert(dist(x, z, a, b) > 2.6, who .. " задевает " .. other)
		end
		for other, r2 in pairs(R.Routes) do
			if other ~= who then
				for _, p in ipairs(r2) do
					assert(dist(x, z, p[1], p[2]) > 3, who .. " и " .. other .. " на одной дорожке")
				end
			end
		end
	end
end
-- каждая роль описана, порядок без повторов
local seen = {}
for _, who in ipairs(R.Order) do
	assert(not seen[who] and R.Cast[who] and R.Cast[who].models[1], who)
	assert(R.Routes[who] or R.Stand[who] or R.Cast[who].balcony or who == "dog", who .. " без места")
	seen[who] = true
end
for who in pairs(R.Cast) do
	assert(seen[who], who .. " не в порядке показа")
end
-- стирка: движется плавно, вещи не прыгают, бывает и всё развешано, и пусто
local px, _, _, _, ps = R.laundry(0)
local full, empty = 0, false
local n = #R.Laundry
for i = 1, 2 * R.LAUNDRY_TIME / 0.05 do
	local x, _, act, reach, shown = R.laundry(i * 0.05)
	assert(math.abs(x) < 4.6 and math.abs(x - px) < 0.4, "хозяйка прыгнула")
	assert(reach >= 0 and reach <= 1)
	local sum = 0
	for j = 1, n do
		assert(math.abs(shown[j] - ps[j]) < 0.12, "бельё прыгнуло")
		sum += shown[j]
	end
	full += sum == n and 0.05 or 0
	empty = empty or sum == 0
	px, ps = x, shown
end
assert(full > 2 * 30 and empty, "бельё должно подолгу висеть и иногда сниматься")
print("жители лобби: маршруты, места и стирка в порядке")
