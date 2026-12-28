-- ModuleScript "YetiRules" -> ReplicatedStorage.Shared
-- Бой с йети-рыбаком, арка «Йети»: выбор приёма и форма опасных зон. Без Roblox-сервисов, проверяет tests/yeti.py.
-- Числа урона и темпа — в TrialRules.Monsters.Yeti, поведение на сервере — Server.Trials.Yeti, верёвку, тень под льдом,
-- рыбину и воду у игрока рисует YetiFx по этим же формулам.
--
-- Зона ведёт героя и целит на шаг вперёд, за LOCK секунд до удара замирает и вспыхивает: тогда и пора уходить.
--
--   крюк            — узкая полоса далеко вперёд: попал — подтащил героя к себе. Шаг вбок;
--   мороженая рыба  — две быстрые оплеухи широким веером перед собой: отойти назад или за спину;
--   подлёдный клёв  — тень плывёт подо льдом к герою, замирает, и из-подо льда выныривает рыбина: выйти из круга;
--   бур             — на половине здоровья, один раз: пробивает лёд, от него бегут трещины. Стоять между ними, потом перешагнуть
--                     прыжком: в воде больно и вязко, через CRACK_LIFE секунд она схватывается льдом. Дальше рыбина выныривает дважды.
-- Перед −Z, правый бок +X, меры в стадах.

local Y = {}

Y.TOUCH = 0.7 -- насколько тело героя шире точки

Y.HOOK_HALF, Y.HOOK_FAR = 1.7, 27 -- половина ширины полосы и куда долетает крюк
Y.PULL_TO, Y.PULL_TIME = 7.5, 0.34 -- на сколько от себя и за сколько секунд подтаскивает

Y.SLAP_R, Y.SLAP_HALF = 9.5, 62 -- радиус веера и половина угла
Y.SLAP_AGAIN = 0.36 -- вторая оплеуха после первой

Y.BITE_R, Y.BITE_REACH = 4.2, 34 -- круг рыбины и как далеко она достаёт

Y.BREAK_AT = 0.5 -- доля здоровья
Y.DRILL_X, Y.DRILL_Z = -1.3, -4.7 -- где бур входит в лёд
Y.RAYS, Y.EDGE = 9, 46.5 -- сколько трещин и край арены от её середины
Y.CRACK_LIFE, Y.CRACK_JUMP = 11, 1.2 -- сколько секунд вода открыта; ноги выше — перепрыгнул
Y.CRACK_AGAIN = 1.2 -- в воде бьёт не чаще
Y.SLOW, Y.SLOW_TIME = 0.6, 0.9 -- доля скорости и секунды после воды

Y.LOCK = { hook = 0.85, slap = 0.8, bite = 0.95 } -- за сколько секунд до удара зона замирает
Y.LEAD = { hook = 0.8, slap = 0.7, bite = 0.85 } -- на сколько секунд вперёд целит по бегущему
Y.TURN = math.rad(240) -- быстрее этого в секунду за героем не поворачивается

local NEAR = 9

-- Чем бить. dist — до героя, n — который это приём с начала боя, last — прошлый, pulled — герой только что на крюке. nil — далеко
function Y.pick(dist, n, last, pulled)
	if pulled and dist <= NEAR + 2 then
		return "slap"
	elseif dist > Y.BITE_REACH then
		return nil
	end
	local list = dist <= NEAR and { "slap", "bite", "slap", "hook" } or dist <= Y.HOOK_FAR and { "hook", "bite" } or { "bite" }
	local move = list[(n - 1) % #list + 1]
	if move == last then
		move = list[n % #list + 1]
	end
	return move ~= last and move or nil
end

function Y.inHook(x, z)
	return math.abs(x) <= Y.HOOK_HALF + Y.TOUCH and -z >= 1 and -z <= Y.HOOK_FAR + Y.TOUCH
end

function Y.inSlap(x, z)
	local d = math.sqrt(x * x + z * z)
	return d <= Y.SLAP_R + Y.TOUCH and d > 0.5 and math.abs(math.deg(math.atan2(x, -z))) <= Y.SLAP_HALF
end

function Y.inBite(dx, dz)
	return dx * dx + dz * dz <= Y.BITE_R * Y.BITE_R
end

-- Трещины вокруг бура: { { x1, z1, x2, z2, ширина }, … } в мировых осях от точки бура. cx, cz — середина арены от той же точки,
-- turn — поворот всего рисунка, радианы. Каждая ломаная из кусков, к краю сужается. Что нарисовано, то и бьёт
local BEND = { 5, 13, 23, 36, 62 }
function Y.cracks(cx, cz, turn)
	local out = {}
	local function inside(x, z)
		return (x - cx) ^ 2 + (z - cz) ^ 2 <= Y.EDGE ^ 2
	end
	for i = 1, Y.RAYS do
		local a = turn + (i + 0.28 * math.sin(i * 2.4)) / Y.RAYS * 2 * math.pi
		local x, z = math.cos(a) * 1.4, math.sin(a) * 1.4
		for j, r in ipairs(BEND) do
			local b = a + 0.13 * math.sin(i * 3.7 + j * 2.1) * (j < #BEND and 1 or 0.5)
			local tx, tz = math.cos(b) * r, math.sin(b) * r
			local cut = not inside(tx, tz)
			if cut then -- до самой стены, не дальше
				local lo, hi = 0, 1
				for _ = 1, 12 do
					local k = (lo + hi) / 2
					if inside(x + (tx - x) * k, z + (tz - z) * k) then
						lo = k
					else
						hi = k
					end
				end
				tx, tz = x + (tx - x) * lo, z + (tz - z) * lo
			end
			if (tx - x) ^ 2 + (tz - z) ^ 2 > 1 then
				table.insert(out, { x, z, tx, tz, 1.5 - 0.14 * j })
			end
			if cut then
				break
			end
			x, z = tx, tz
		end
	end
	return out
end

-- На трещине ли точка (от бура). up — высота ног надо льдом
function Y.onCrack(list, x, z, up)
	if up > Y.CRACK_JUMP then
		return false
	end
	for _, c in ipairs(list) do
		local dx, dz = c[3] - c[1], c[4] - c[2]
		local k = math.clamp(((x - c[1]) * dx + (z - c[2]) * dz) / (dx * dx + dz * dz), 0, 1)
		if (x - c[1] - dx * k) ^ 2 + (z - c[2] - dz * k) ^ 2 <= (c[5] / 2 + 0.35) ^ 2 then
			return true
		end
	end
	return false
end

return Y
