-- Проверка боя с минотавром без Studio: luau tests/minotaur.luau
local R = require("../src/shared/MinotaurRules")

local failed = 0
local function check(ok, text)
	if not ok then
		failed += 1
		print("ОШИБКА: " .. text)
	end
end

-- Таран: полоса всегда кончается у стены, рога входят в неё, а корень остаётся внутри
local LEASH = 45
for i = 0, 200 do
	local a, r = i * 2.399, 40 * math.sqrt(i / 200)
	local px, pz = math.cos(a) * r, math.sin(a) * r
	local d = i * 1.7
	local dx, dz = math.cos(d), math.sin(d)
	local len = R.toWall(px, pz, dx, dz, 0, 0, LEASH + 3)
	local nose = math.sqrt((px + dx * (len + R.NOSE)) ^ 2 + (pz + dz * (len + R.NOSE)) ^ 2)
	local root = math.sqrt((px + dx * len) ^ 2 + (pz + dz * len) ^ 2)
	check(len == 0 or math.abs(nose - LEASH - 3) < 1e-6, "рога не дошли до стены: " .. nose)
	check(root <= LEASH + 3, "корень вышел за стену: " .. root)
end

-- Взмах: спереди достаёт, за спиной и дальше радиуса нет
check(R.inSweep(0, -8) and R.inSweep(7, -7) and R.inSweep(-7, -7), "взмах спереди")
check(not R.inSweep(0, 8) and not R.inSweep(0, 2) and not R.inSweep(8, 3), "за спиной безопасно")
check(not R.inSweep(0, -16), "дальше радиуса безопасно")

-- Трещины: при любом повороте рисунка есть где стоять между кольцами, и из каждого кольца есть проход
for turn = 0, 3 do
	local list = R.cracks(turn)
	check(#list == 15, "15 трещин, а не " .. #list)
	check(R.onCrack(list, 0, 0, 0), "под секирой бьёт")
	check(not R.onCrack(list, R.RINGS[1] + 0.2, 1, 4), "в прыжке не задевает")
	local prev = R.CORE
	for i, r in ipairs(R.RINGS) do
		local mid = (prev + r) / 2
		for k = 0, 40 do
			local x = -mid + 2 * mid * k / 40
			check(not R.onCrack(list, x, -mid, 0) or i == 1 and x * x + mid * mid <= R.CORE ^ 2, "между кольцами безопасно: " .. x .. " " .. mid)
		end
		local side = R.doorSide(i, turn)
		local at = ({ [0] = { 0, -r }, { r, 0 }, { 0, r }, { -r, 0 } })[side]
		check(not R.onCrack(list, at[1], at[2], 0), "проход в кольце " .. i .. " закрыт")
		local other = ({ [0] = { 0, r }, { -r, 0 }, { 0, -r }, { r, 0 } })[side]
		check(R.onCrack(list, other[1], other[2], 0), "кольцо " .. i .. " не бьёт")
		prev = r
	end
end

-- Приёмы: на любом расстоянии за 12 приёмов есть таран, один и тот же приём три раза подряд не идёт
for _, dist in ipairs({ 4, 10, 16, 30 }) do
	local last, same, charges = nil, 0, 0
	for n = 1, 12 do
		local move = R.pick(dist, n, last) or "charge"
		same = move == last and same + 1 or 1
		charges += move == "charge" and 1 or 0
		check(same < 3 or dist > R.FAR, "приём " .. move .. " три раза подряд на " .. dist)
		last = move
	end
	check(charges >= 2, "таран бывает и на расстоянии " .. dist)
end

print(failed == 0 and "минотавр: всё верно" or failed .. " ошибок")
if failed > 0 then
	error("есть ошибки")
end
