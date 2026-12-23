-- Луговая трава: где растёт и как приминается. Запуск: luau tests/grass.luau
-- Сам клиентский скрипт на рельефе проверяет python3 tests/preview/render.py grass
local R = require("../src/shared/GrassRules")
local Config = require("../src/shared/Config")

local camps = R.camps(Config)
assert(#camps == 2 * #Config.Creeps.camps, "кэмпы обеих сторон")
for _, c in ipairs(Config.Creeps.camps) do
	local safe = (Config.Creeps.levels[c.level].hazards or {}).safe
	for _, a in ipairs(camps) do
		assert(not safe or math.abs(a.x) ~= c.x or a.z ~= c.z or a.clear > safe.area, "трава на краю обвала: " .. c.kind)
	end
end
local n, empty, kinds, seen = 0, 0, { 0, 0, 0 }, {}
for i = -100, 100 do
	for j = -55, 55 do
		local x, z, yaw, kind, tall = R.tuft(i, j, 3, camps)
		if x then
			n += 1
			kinds[kind] += 1
			assert(x >= i * 3 and x < (i + 1) * 3 and z >= j * 3 and z < (j + 1) * 3, "пучок вышел из клетки")
			assert(tall > 0.25 and tall < 1.6 and yaw >= 0 and yaw <= 2 * math.pi, "высота " .. tall)
			for _, c in ipairs(camps) do
				assert((x - c.x) ^ 2 + (z - c.z) ^ 2 >= c.clear ^ 2, "трава на арене кэмпа")
			end
			local x2, z2, _, kind2 = R.tuft(i, j, 3, camps)
			assert(x2 == x and z2 == z and kind2 == kind, "у разных игроков разная трава")
			seen[string.format("%.2f", x - i * 3)] = true
		else
			empty += 1
		end
	end
end
assert(n > 4 * empty, "луг слишком редкий")
assert(kinds[1] > n * 0.6 and kinds[2] > n * 0.02 and kinds[3] > n * 0.02, "виды: " .. table.concat(kinds, " "))
local spread = 0
for _ in pairs(seen) do
	spread += 1
end
assert(spread > 150, "места в клетках повторяются: " .. spread)

-- нажим: под ногами полный, на краю ноль, сбоку трава ложится от идущего, под ногами — по ходу
local p, gx, gz = R.press(0.1, 0, 0, 0, 16, 0, R.PressRadius)
assert(p == 1 and gx > 0.9, "под ногами трава ложится по ходу")
p, gx, gz = R.press(0, 1.6, 0, 0, 16, 0, R.PressRadius)
assert(p > 0.2 and gz > 0.5, "сбоку трава ложится в сторону")
assert(R.press(0, R.PressRadius, 0, 0, 16, 0, R.PressRadius) == 0)
p, gx, gz = R.press(5, 5, 5, 5, 0, 0, R.PressRadius)
assert(p == 1 and math.abs(gx * gx + gz * gz - 1) < 1e-6, "герой ровно на пучке: направление не число")

-- след: ложится быстро, лежит, потом поднимается; одинаково при 60 и 10 кадрах
for _, fps in ipairs({ 60, 10 }) do
	local s = { p = 0, gx = 0, gz = 0, hold = 0 }
	for _ = 1, math.ceil(0.3 * fps) do
		R.step(s, 1, 1, 0, 1 / fps)
	end
	assert(s.p > 0.95, "трава ложится слишком медленно: " .. s.p)
	local t, half = 0, nil
	while R.step(s, 0, 0, 0, 1 / fps) do
		t += 1 / fps
		if s.p < 0.5 then
			half = half or t
		end
		assert(t < 10, "трава не поднялась")
	end
	assert(half > 1 and half < 2 and t > 3, "след держится " .. t .. " с")
end
local h, lean = R.shape(0)
assert(h == 1 and lean == 0)
h, lean = R.shape(1)
assert(h > 0.1 and h < 0.4 and lean < 0.6)
print(string.format("трава: %d пучков на поле, пустых клеток %d, цветов %d, высоких %d", n, empty, kinds[2], kinds[3]))

-- ярусы сменяют друг друга без просвета, дальний край сходит на нет плавно
for _, g in ipairs({ Config.Graphics.Grass, Config.Lite and Config.Lite.Grass or Config.Graphics.Lite.Grass }) do
	local list = { { To = g.Radius, Fade = g.Fade } }
	table.move(g.Far, 1, #g.Far, 2, list)
	local last = nil
	for d = 0, list[#list].To + 5 do
		local sum = 0
		for n, t in ipairs(list) do
			local prev = list[n - 1]
			sum += R.grown(d, prev and prev.To or 0, prev and prev.Fade or 1, t.To, t.Fade)
		end
		assert(d > list[#list].To - list[#list].Fade or sum > 0.95, "просвет между ярусами на " .. d)
		assert(last == nil or math.abs(sum - last) < 0.2, "ступенька травы на " .. d)
		last = sum
	end
	assert(last == 0, "за дальним краем трава")
	assert(list[#list].To >= 150, "край травы слишком близко")
end
print("ярусы травы: край не виден")

-- Когда кадров мало, клетки убираются ровно: без строк и пятен из трёх пустых клеток подряд
for _, keep in ipairs({ 1, 0.8, 0.6 }) do
	local left = 0
	for i = -50, 49 do
		for j = -50, 49 do
			left += R.kept(i, j, keep) and 1 or 0
			assert(R.kept(i, j, keep) or R.kept(i + 1, j, keep) or R.kept(i + 2, j, keep), "пустая полоса по X")
			assert(R.kept(i, j, keep) or R.kept(i, j + 1, keep) or R.kept(i, j + 2, keep), "пустая полоса по Z")
		end
	end
	assert(math.abs(left / 10000 - keep) < 0.001, "осталось не столько клеток: " .. left)
end
print("прореживание травы: без проплешин")
