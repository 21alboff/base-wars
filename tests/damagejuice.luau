-- Сочный урон без Studio: luau tests/damagejuice.luau
local J = require("../src/shared/DamageJuice")

local failed = 0
local function check(ok, text)
	if not ok then
		failed += 1
		print("ОШИБКА: " .. text)
	end
end

for _, fps in ipairs({ 7, 30, 60 }) do
	local dt = 1 / fps
	local name = fps .. " к/с: "
	local function run(b, time)
		local last, busy = b.fill, true
		for _ = 1, math.ceil(time * fps) do
			busy = J.step(b, dt)
			check(b.chunk >= b.fill, name .. "белый кусок короче полоски")
			check(b.fill >= 0 and b.fill <= 1 and b.chunk <= 1, name .. "полоска в границах")
			last = b.fill
		end
		return busy, last
	end
	-- удар: полоска съезжает плавно, белый кусок ждёт и стекает, всё успокаивается
	local b = J.bar(1)
	check(not J.step(b, dt), name .. "целая полоска работает зря")
	J.set(b, 0.6)
	check(b.fill == 1, name .. "полоска прыгнула")
	J.step(b, 1 / 60)
	check(b.fill < 1 and b.fill > 0.62, name .. "спад не плавный")
	run(b, 0.2)
	check(b.fill < 0.66 and b.chunk > 0.95, name .. "кусок не подождал")
	check(not run(b, 1.2), name .. "полоска не успокоилась")
	check(b.fill == 0.6 and b.chunk == 0.6 and b.hit == 0, name .. "итог полоски")
	-- быстрые удары копят один кусок
	J.set(b, 0.5)
	run(b, 0.15)
	J.set(b, 0.4)
	run(b, 0.15)
	check(b.chunk > 0.58, name .. "второй удар сбросил кусок")
	-- лечение во время спада: наполняется плавно, без вспышки
	run(b, 1.5)
	J.set(b, 0.9)
	check(b.healing and b.hit == 0, name .. "лечение трясёт полоску")
	J.step(b, 1 / 60)
	check(b.fill > 0.4 and b.fill < 0.6, name .. "лечение прыгнуло")
	check(not run(b, 2) and b.fill == 0.9 and not b.healing, name .. "лечение не дошло")
	-- насмерть
	J.set(b, 0)
	run(b, 1.5)
	check(b.fill == 0 and b.chunk == 0, name .. "пустая полоска")
end

-- капля яда не трясёт, сильный удар трясёт сильнее слабого
do
	local a, b, c = J.bar(1), J.bar(1), J.bar(1)
	J.set(a, 0.998)
	J.set(b, 0.95)
	J.set(c, 0.6)
	check(a.hit == 0, "яд трясёт полоску")
	check(b.hit > 0 and c.power > b.power, "толчок не зависит от удара")
	local flash, grow, x, y = J.punch(c)
	check(flash > 0.5 and flash <= 1 and grow > 0 and grow < 0.15 and math.abs(x) <= 1.3 and math.abs(y) <= 1.3, "вспышка и толчок")
end

-- цвета
do
	local r, g = J.color(1)
	check(g > 180 and r < 120, "полная не зелёная")
	r, g = J.color(0.45)
	check(r > 220 and g > 180, "середина не жёлтая")
	r, g = J.color(0.2)
	check(r > 220 and g < 80, "на исходе не красная")
	local last
	for i = 0, 100 do
		local cr, cg, cb = J.color(i / 100)
		if last then
			check(math.abs(cr - last[1]) + math.abs(cg - last[2]) + math.abs(cb - last[3]) < 45, "цвет скачет на " .. i)
		end
		last = { cr, cg, cb }
	end
end

-- размер по урону
do
	local t = J.typical()
	check(J.size(50, J.usual(t)) == 1, "первый удар не обычный")
	for _, a in ipairs({ 100, 12, 13, 12, 14, 12 }) do
		J.learn(t, a)
	end
	check(J.usual(t) <= 14, "один сильный удар сбил обычный")
	check(J.size(4, 12) < J.size(12, 12) and J.size(12, 12) < J.size(24, 12) and J.size(24, 12) < J.size(48, 12) + 0.3, "размер не растёт с уроном")
	check(J.size(1e6, 12) <= 1.7 and J.size(0.1, 12) >= 0.7, "размер без границ")
	for _ = 1, 9 do
		J.learn(t, 300)
	end
	check(J.usual(t) == 300, "новое оружие не стало обычным")
end

-- шесть быстрых ударов по одной цели: цифры не перекрываются, первые две — в разные стороны
do
	local busy, first = {}, {}
	for i = 1, 8 do
		local dx, dy, free = J.place(500, 300, 48, 28, busy, i % 2 == 1 and 1 or -1)
		check(free, "цифре " .. i .. " нет места")
		table.insert(busy, { 500 + dx, 300 + dy, 48, 28 })
		first[i] = dx
	end
	check(first[1] > 0 and first[2] < 0, "не в разные стороны")
	for i = 1, #busy do
		for j = i + 1, #busy do
			check(math.abs(busy[i][1] - busy[j][1]) >= 48 or math.abs(busy[i][2] - busy[j][2]) >= 28, "цифры " .. i .. " и " .. j .. " легли друг на друга")
		end
	end
end

-- у краёв и в углах телефона цифры остаются на экране целиком и не ложатся друг на друга
for _, at in ipairs({ { 538, 150 }, { 4, 150 }, { 270, 3 }, { 540, 3 }, { 2, 300 }, { 700, -80 } }) do
	local busy = {}
	for i = 1, 4 do
		local dx, dy, free = J.place(at[1], at[2], 60, 32, busy, i % 2 == 1 and 1 or -1, 544, 306)
		local x, y = at[1] + dx, at[2] + dy
		check(x - 30 >= 0 and x + 30 <= 544 and y - 16 - 32 * J.DRIFT >= 0 and y + 16 <= 306, string.format("цифра за краем: %d, %d", x, y))
		check(i > 2 or free, "у края нет места второй цифре")
		table.insert(busy, { x, y, 60, 32 })
	end
end

-- жизнь цифры
do
	local out0, _, s0, f0 = J.number(0, J.LIFE)
	local out1, up1, s1, f1, _, drift = J.number(J.LIFE, J.LIFE)
	check(out0 == 0 and s0 < 0.5 and f0 == 0, "начало цифры")
	check(out1 == 1 and math.abs(up1 - 1) < 1e-6 and drift == J.DRIFT and math.abs(s1 - 1) < 0.01 and f1 == 1, "конец цифры")
	local _, _, peak = J.number(J.POP, J.LIFE)
	check(peak > 1.2, "цифра не выскакивает")
	local _, _, _, mid = J.number(J.LIFE * 0.5, J.LIFE)
	check(mid == 0, "цифра тает слишком рано")
	local shook = false
	for i = 0, 20 do
		local _, _, _, _, calm = J.number(i / 30, J.LIFE)
		local _, _, _, _, crit = J.number(i / 30, J.CRIT_LIFE, true)
		check(calm == 0, "обычная цифра дрожит")
		shook = shook or math.abs(crit) > 0.5
	end
	check(shook, "крит не дрожит")
end

-- толпа: своя цифра вытесняет чужую, чужая своих не трогает
do
	local list = { { own = true, t = 0.9 }, { own = false, t = 0.1 }, { own = false, t = 0.3 }, { own = true, t = 0.2 } }
	check(J.evict(list, true) == 3 and J.evict(list, false) == 3, "вытесняется не та цифра")
	check(J.evict({ { own = true, t = 0.5 } }, false) == nil, "чужая вытеснила свою")
	check(J.evict({ { own = true, t = 0.5 }, { own = true, t = 0.7 } }, true) == 2, "вытеснена не самая старая")
end

if failed > 0 then
	error(failed .. " проверок не прошло")
end
print("сочный урон: всё в порядке")
