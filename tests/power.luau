-- Сила армий для полосы и мини-карты без Studio: luau tests/power.luau
local Config = require("../src/shared/Config")
local P = require("../src/shared/ArmyPower")
local Army = require("../src/shared/Army").new(Config)
local Sim = require("../src/shared/BattleSim").new(Config)

local failed = 0
local function check(ok, text)
	if not ok then
		failed += 1
		print("ОШИБКА: " .. text)
	end
end
local function near(a, b, eps)
	return math.abs(a - b) <= (eps or 0.01)
end

local function unit(side, lane, hp, dmg, cd, extra)
	local u = { side = side, lane = lane, hp = hp, dmg = dmg, cooldown = cd, x = 0, z = 0 }
	for k, v in pairs(extra or {}) do
		u[k] = v
	end
	return u
end

-- Пустое поле: силы нет, полоса посередине, никто не впереди
local r = P.compute({})
check(r.total[1] == 0 and r.total[2] == 0, "пустое поле: сила 0")
check(P.share(0, 0) == 0.5, "пустое поле: полоса посередине")
check(P.leader(0, 0) == 0, "пустое поле: поровну")

-- Один копейщик: корень из 110 × 10
r = P.compute({ unit(1, 2, 110, 10, 1) })
check(near(r.total[1], math.sqrt(1100)), "один боец: корень из здоровья × урона в секунду")
check(r.total[2] == 0 and r.count[1] == 1, "у врага ноль")

-- Вдвое больше одинаковых бойцов — вдвое больше силы
local one = P.compute({ unit(1, 2, 100, 10, 1) }).total[1]
local two = P.compute({ unit(1, 2, 100, 10, 1), unit(1, 2, 100, 10, 1) }).total[1]
check(near(two, one * 2), "двое бойцов вдвое сильнее одного")

-- Мёртвые не считаются, перезарядка делит урон
r = P.compute({ unit(1, 1, 0, 50, 1), unit(2, 1, 100, 20, 2) })
check(r.total[1] == 0, "мёртвый боец не даёт силы")
check(near(r.total[2], math.sqrt(100 * 10)), "урон делится на перезарядку")

-- Линии: ополчение в общую силу входит, в силу линии нет
r = P.compute({ unit(1, 1, 100, 10, 1), unit(1, 2, 100, 10, 1, { isMilitia = true }), unit(2, 3, 100, 10, 1) })
check(near(r.lanes[1][1], math.sqrt(1000)) and r.lanes[2][1] == 0 and near(r.lanes[3][2], math.sqrt(1000)), "силы по линиям")
check(near(r.total[1], math.sqrt(200 * 20)), "ополчение входит в общую силу")

-- Кто впереди
check(P.leader(120, 100) == 1, "120 против 100 — мы сильнее")
check(P.leader(100, 104) == 0, "разница 2% — поровну")
check(P.leader(50, 100) == -1, "50 против 100 — враг сильнее")
check(near(P.share(30, 10), 0.75), "доля 75%")

-- Уровень армии поднимает силу волны: волна 3 уровня сильнее волны 1 уровня
local function wavePower(level)
	local st = Army.newState()
	st.level = level
	local m = Sim.newMatch()
	Sim.buildBases(m)
	Sim.spawnWave(m, 1, Army.wave(st, 1), Army.multiplier(st), 99, Army.siegeMult(st))
	return P.compute(m.units).total[1]
end
local p1, p3 = wavePower(1), wavePower(3)
print(string.format("Сила первой волны: 1 уровень %.0f, 3 уровень %.0f", p1, p3))
check(p1 > 0 and p3 > p1, "волна 3 уровня сильнее волны 1 уровня")

-- Пачка для клиента: туда и обратно
local units = {
	unit(1, 1, 100, 10, 1, { x = -300, z = -150 }),
	unit(2, 3, 100, 10, 1, { x = 200, z = 100 }),
	unit(2, 3, 0, 10, 1, { x = 0, z = 0 }),
}
local power = P.compute(units)
local towers = { {}, {} }
for s = 1, 2 do
	for lane = 1, 3 do
		towers[s][lane] = { true, s == 1, false, lane == 2 }
	end
end
local camps = { true, false, true, false, false, true, true, true, false, false, false, true }
local b = P.pack({ total = power.total, lanes = power.lanes, towers = towers, camps = camps,
	heroes = { { -120.5, 33.25 }, nil }, units = units }, Config.Map.HalfX, Config.Map.HalfZ)
local u = P.unpack(b, Config.Map.HalfX, Config.Map.HalfZ)
check(u ~= nil, "пачка читается")
check(near(u.total[1], power.total[1], 0.01) and near(u.lanes[3][2], power.lanes[3][2], 0.01), "силы доходят")
check(#u.dots == 2, "в пачке только живые бойцы")
check(u.dots[1][1] == 1 and near(u.dots[1][2], -300, 3) and near(u.dots[1][3], -150, 2), "точка бойца на месте")
check(u.dots[2][1] == 2 and near(u.dots[2][2], 200, 3) and near(u.dots[2][3], 100, 2), "точка врага на месте")
check(u.towers[1][2][2] == true and u.towers[2][2][2] == false and u.towers[2][2][4] == true and u.towers[1][1][3] == false, "башни доходят")
for i = 1, 12 do
	check(u.camps[i] == camps[i], "кэмп " .. i)
end
check(u.heroes[1] and near(u.heroes[1][1], -120.5, 0.2) and near(u.heroes[1][2], 33.25, 0.2) and u.heroes[2] == nil, "герои доходят")
check(P.unpack(buffer.create(3), 1, 1) == nil, "битая пачка не роняет клиента")
print(string.format("Размер пачки на 2 бойцов: %d байт, на 200: %d байт", buffer.len(b), buffer.len(b) + 198 * 3))

if failed == 0 then
	print("power: всё в порядке")
else
	print("power: ошибок " .. failed)
	error("tests failed")
end
