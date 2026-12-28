-- Высокий босс не закрывает героя: кто заслоняет, прозрачность без мигания, камера отходит и возвращается. Запуск: luau tests/bossview.luau
local R = require("../src/shared/BossViewRules")
local function v(x, y, z) return { X = x, Y = y, Z = z } end

local body = R.Bodies.paladin
local eye, hero = v(0, 12, 20), v(0, 3, 0) -- камера сзади, перёд −Z
assert(R.blocks(eye, hero, v(1, 0, 9), body), "босс между камерой и героем")
assert(R.blocks(eye, hero, v(3, 0, 18), body), "камера внутри босса")
assert(not R.blocks(eye, hero, v(0, 0, -8), body), "босс дальше героя: обычный бой")
assert(not R.blocks(eye, hero, v(8, 0, 6), body), "босс сбоку")
assert(not R.blocks(eye, hero, v(0, 0, 40), body), "босс за спиной камеры")
assert(R.blocks(eye, hero, v(5.5, 0, 9), body, R.MARGIN) and not R.blocks(eye, hero, v(5.5, 0, 9), body), "уже прозрачный держится чуть дольше")
assert(not R.blocks(v(0, 40, 20), v(0, 3, 0), v(0, 0, 14), body), "взгляд поверх головы")

-- босс ходит туда-сюда через луч каждые 0,2 с: прозрачность не мигает
local st, now, low = {}, 0, 1
for i = 1, 180 do
	now += 1 / 60
	local k = R.fade(st, math.floor(now / 0.2) % 2 == 0, now, 1 / 60)
	low = i > 30 and math.min(low, k) or low
end
assert(math.abs(low - R.FADE) < 1e-6, "прозрачность мигает: " .. low)
for _ = 1, 60 do
	now += 1 / 60
	R.fade(st, false, now, 1 / 60)
end
assert(st.fade == 0, "босс открыл героя, а остался прозрачным")

-- камера: Roblox держит расстояние в пределах, которые дали
local function play(z, dist, back, seconds, wish)
	for _ = 1, seconds * 60 do
		local lo, hi = R.zoom(z, back, dist, 1 / 60)
		dist = math.clamp(wish and wish(dist) or dist, lo or 0.5, hi or 32)
	end
	return dist
end
local z = {}
local d = play(z, 12.5, 20, 2)
assert(d == 20, "камера не отошла: " .. d)
assert(play(z, d, nil, 2) == 12.5 and z.at == nil, "камера не вернулась на место")
z = {}
assert(play(z, 27, 20, 1) == 27 and play(z, 27, nil, 1) == 27, "кто стоял дальше, того не трогаем")
z = {}
d = play(z, 12.5, 20, 2, function(x) return x < 28 and x + 1 or x end)
assert(d >= 28 and play(z, d, nil, 1) == d, "за бой отодвинул сам: так и осталось")
z = {}
d = play(z, 12.5, 20, 2)
d = play(z, d, nil, 0.2)
d = play(z, d, 20, 2)
assert(d == 20 and play(z, d, nil, 2) == 12.5, "новый бой посреди возврата сбил прежнее место")

assert(select(1, R.along(0, 10, 45, 0, 4, 25, 46)) == 0 and select(3, R.along(0, 10, 45, 0, 4, 25, 46)) == 45 and select(1, R.along(20, 10, 30, 0, 4, 30, 46)) == 20, "герой не у стены: камеру не трогаем")
-- герой у стены: edge 46, стена с 48. a — угол камеры от радиуса: 90 — вдоль стены, 0 — прямо за спиной
local function wall(hero, back, a)
	local x, z = hero + back * math.cos(math.rad(a)), back * math.sin(math.rad(a))
	local nx, ny, nz = R.along(x, 10, z, hero, 4, 0, 46)
	local dx, dz = nx - hero, nz
	local dist = math.sqrt(dx * dx + dz * dz)
	local turn = math.deg(math.acos(math.clamp((dx * math.cos(math.rad(a)) + dz * math.sin(math.rad(a))) / dist, -1, 1)))
	return math.sqrt(nx * nx + nz * nz), dist, turn, nx, nz
end
for _, back in ipairs({ 13, 20 }) do
	for hero = 40, 47 do
		local r, dist, turn = wall(hero, back, 90)
		assert(r <= 46.6 and dist > 10 and turn < 16, string.format("вдоль стены: герой %d, камера на %.1f, до героя %.1f, вбок %.0f", hero, r, dist, turn))
		local r0, d0 = wall(hero, back, 0)
		assert(math.abs(d0 - back) < 1e-6 and r0 > 46, "камеру за спиной не трогаем")
		local lastX, lastZ = nil, nil
		for a = 180, 0, -1 do -- поворот камеры без рывков
			local _, d, t, x, z = wall(hero, back, a)
			assert(d > 6 and t < 16, string.format("герой %d, угол %d: до героя %.1f, вбок %.0f", hero, a, d, t))
			assert(not lastX or math.sqrt((x - lastX) ^ 2 + (z - lastZ) ^ 2) < 1, string.format("рывок камеры: герой %d, угол %d", hero, a))
			lastX, lastZ = x, z
		end
	end
end
print("высокий босс не закрывает героя: всё верно")
