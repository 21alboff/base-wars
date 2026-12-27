-- ModuleScript "GravediggerRules" -> ReplicatedStorage.Shared
-- Бой с могильщиком, арка «Могильщик»: выбор приёма и форма опасных зон. Без Roblox-сервисов, проверяет
-- tests/gravedigger.py. Числа урона и темпа — в TrialRules.Monsters.Gravedigger, поведение на сервере — Server.Trials.Gravedigger,
-- землю, яму и свет фонаря у игрока рисует GravediggerFx по этим же формулам.
--
-- Замахнувшись, он ведёт зону за героем и целит на шаг вперёд: стоять, бежать прямо и кружить одинаково опасно (просьба ilias
-- 27.12: увернуться было слишком легко). За LOCK секунд до удара зона замирает и вспыхивает: тогда и пора уходить.
--
--   удар плашмя   — замах, узкая полоса прямо перед ним: шаг вбок;
--   бросок земли  — веер перед ним; попала — SLOW_TIME секунд герой идёт медленнее. Уйти за край или за спину;
--   яма           — круг под героем: выйти, пока могильщик копает. Яма ещё PIT_LIFE секунд открыта, шагнувший в неё
--                   проваливается на PIT_HOLD секунд;
--   кости         — на половине здоровья, один раз: стучит черенком, рядом встают два слабых скелета.
-- Перед −Z, правый бок +X, меры в стадах.

local G = {}

G.TOUCH = 0.7 -- насколько тело героя шире точки

G.SLAP_X, G.SLAP_HALF = -0.9, 2.3 -- лопата падает чуть левее середины
G.SLAP_NEAR, G.SLAP_FAR = 1, 12

G.THROW_R, G.THROW_HALF = 16, 32 -- радиус веера и половина угла
G.SLOW, G.SLOW_TIME = 0.6, 2 -- доля скорости и секунды

G.PIT_R, G.PIT_REACH = 3.6, 24 -- радиус ямы и как далеко он её копает
G.PIT_LIFE, G.PIT_HOLD = 4.5, 1.6
G.PIT_JUMP = 1.2 -- ноги выше — перепрыгнул

G.BONES_AT, G.BONES = 0.5, 2 -- доля здоровья и сколько скелетов
G.BONES_HP = 0.05 -- здоровье скелета от здоровья могильщика
G.BITE_AHEAD, G.BITE_R = 2.4, 3 -- удар скелета: круг перед ним

G.LOCK = { slap = 0.6, throw = 0.8, pit = 0.75 } -- за сколько секунд до удара зона замирает
G.LEAD = { slap = 0.6, throw = 0.75, pit = 0.75 } -- на сколько секунд вперёд целит по бегущему
G.TURN = math.rad(260) -- быстрее этого в секунду за героем не поворачивается

local NEAR, FAR = 11, 17

-- Чем бить. dist — до героя, n — который это приём с начала боя, last — прошлый. nil — герой далеко, надо подойти
function G.pick(dist, n, last)
	local list = dist <= NEAR and { "slap", "throw", "slap", "pit" } or dist <= FAR and { "throw", "pit" } or { "pit" }
	if dist > G.PIT_REACH then
		return nil
	end
	local move = list[(n - 1) % #list + 1]
	if move == last then
		move = list[n % #list + 1]
	end
	return move ~= last and move or nil
end

function G.inSlap(x, z)
	return math.abs(x - G.SLAP_X) <= G.SLAP_HALF + G.TOUCH and -z >= G.SLAP_NEAR - G.TOUCH and -z <= G.SLAP_FAR + G.TOUCH
end

function G.inThrow(x, z)
	local d = math.sqrt(x * x + z * z)
	return d <= G.THROW_R and d > 0.5 and math.abs(math.deg(math.atan2(x, -z))) <= G.THROW_HALF -- ровно нарисованный веер
end

-- dx, dz — от середины ямы, up — высота ног над полом
function G.inPit(dx, dz, up)
	return up <= G.PIT_JUMP and dx * dx + dz * dz <= G.PIT_R * G.PIT_R
end

return G
