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
print("высокий босс не закрывает героя: всё верно")
