-- Живность лобби: смена караула и голуби. Запуск: luau tests/lobbylife.luau
local R = require("../src/shared/LobbyLifeRules")
local C = R.CYCLE
assert(R.CEREMONY < C * 0.5, "смена караула длиннее половины цикла")
-- плавно и без наложений: за шаг страж не прыгает, двое не проходят друг сквозь друга, на посту всегда кто-то стоит
local dt, prev = 0.05, {}
local sawSalute, sawOpen = false, false
for i = 0, 2 * C / dt do
	local t = i * dt
	local pos, onDuty = {}, 0
	for s = 1, 4 do
		local x, z, yaw, moving, visible, salute = R.guard(s, t)
		assert(x == x and z == z and yaw == yaw, "не число")
		if visible then
			if prev[s] then
				local d = math.sqrt((x - prev[s][1]) ^ 2 + (z - prev[s][2]) ^ 2)
				assert(d <= R.WALK * dt * 1.5 + 1e-6, "страж " .. s .. " прыгнул в " .. t)
				assert(moving or d < R.WALK * dt * 1.01 + 1e-6, "страж скользит стоя")
			end
			assert(z > 0 == false or R.gate(t) > 0.95 or z >= R.INSIDE - 1e-6, "страж прошёл сквозь закрытые ворота в " .. t)
			assert((x < 0) == (s % 2 == 1), "страж не на своей стороне")
			for q, p in pairs(pos) do
				assert(math.sqrt((x - p[1]) ^ 2 + (z - p[2]) ^ 2) > 2.8, "стражи " .. s .. " и " .. q .. " столкнулись в " .. t)
			end
			pos[s] = { x, z }
			if math.abs(math.abs(x) - R.POST.x) < 0.01 and z < 0 then
				onDuty += 1
			end
		end
		prev[s] = visible and { x, z } or nil
		sawSalute = sawSalute or salute ~= nil
	end
	assert(onDuty >= 2 or R.gate(t) > 0, "пост пуст в " .. t)
	if t % C > R.CEREMONY + 1 then
		assert(onDuty == 2 and R.gate(t) == 0, "после смены стоят двое, ворота закрыты")
		for s = 1, 4 do
			local _, _, yaw, moving, visible = R.guard(s, t)
			assert(not visible or (yaw == 0 and not moving), "страж на посту смотрит на площадь")
		end
	end
	sawOpen = sawOpen or R.gate(t) == 1
end
assert(sawSalute and sawOpen, "нет приветствия или ворота не открываются")
local function who(t)
	local _, _, _, _, v = R.guard(1, t)
	return v
end
assert(who(C - 1) ~= who(2 * C - 1), "пары чередуются")

-- голуби: места кормёжки внутри площади, вдали от статуи, кругов и точки появления
for _, f in ipairs(R.Feeding) do
	local r = math.sqrt(f.x ^ 2 + f.z ^ 2)
	assert(r + R.FEED_R < 68 and r - R.FEED_R > 21, "место кормёжки у стены или в чаше")
	for _, deg in ipairs({ -30, -54, 30, 54 }) do
		local a = math.rad(deg)
		assert(math.sqrt((f.x - math.cos(a) * 58) ^ 2 + (f.z - math.sin(a) * 58) ^ 2) > 7 + R.FEED_R, "голуби в круге боя")
	end
end
local rng = { NextInteger = function(_, a, _b) return a end }
assert(R.feedingSpot({}, {}, rng) == 1)
assert(R.feedingSpot({ { x = -38, z = -26 } }, {}, rng) == 2, "стая не садится к игроку")
assert(R.feedingSpot({}, { true, true, true, true, true }, rng) == nil)
assert(R.nearest(0, 0, { { x = 3, z = 4 }, { x = 30, z = 0 } }) == 5)
local far = R.Roosts[R.roost(-38, -26)]
assert(far.deg == 20 or far.deg == 60 , "стая летит прочь")
do -- на башне голуби сидят по кругу крыши, на стене — в просвете и на зубцах
	local x, y, z = R.seat(R.Roosts[2], 4.5)
	local a = math.rad(104)
	assert(y == 47 and math.abs(math.sqrt((x - math.cos(a) * 76) ^ 2 + (z - math.sin(a) * 76) ^ 2) - 10.7) < 0.01, "голубь не на крыше башни")
	assert(select(2, R.seat(R.Roosts[4], 0)) == 23.3 and select(2, R.seat(R.Roosts[4], 3)) == 25.6, "голубь не на стене")
end
assert(R.arc(0, 10, 5, 0) == 0 and R.arc(0, 10, 5, 1) == 10 and R.arc(0, 10, 5, 0.5) == 10)
print("lobbylife: в порядке")
