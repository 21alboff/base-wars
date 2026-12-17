-- Проверка правил боя героя без Studio: luau tests/hero.luau
local Config = require("../src/shared/Config")
local C = require("../src/shared/HeroCombat").new(Config)
local H = Config.Hero

local failed = 0
local function check(ok, text)
	if not ok then
		failed += 1
		print("ОШИБКА: " .. text)
	end
end

-- Серия: 1 → 2 → 3 → 1, и сбрасывается, если ждать дольше окна
check(C.nextCombo(0, 0) == 1, "первый удар серии")
check(C.nextCombo(1, 0.5) == 2, "второй удар серии")
check(C.nextCombo(2, 0.5) == 3, "третий удар серии")
check(C.nextCombo(3, 0.5) == 1, "после третьего снова первый")
check(C.nextCombo(2, H.light.comboWindow + 0.01) == 1, "серия сбрасывается после паузы")

-- Урон: третий удар 150%, сильный 220%, в падении +50% и признак крита
check(C.damage(12, "light", 1, false) == 12, "обычный удар 12")
check(C.damage(12, "light", 3, false) == 18, "третий удар 18")
check(C.damage(12, "heavy", 0, false) == 26, "сильный удар 26")
local d, crit = C.damage(12, "light", 1, true)
check(d == 18 and crit, "удар в падении 18 и крит")

-- Тычок: сила по виду удара, разбег +50%, вес и блок режут
check(C.knockKind("light", 1) == "weak" and C.knockKind("light", 3) == "medium" and C.knockKind("heavy", 0) == "strong", "сила тычка по удару")
local s1 = C.knockSpeed("strong", false, 0, false)
local s2 = C.knockSpeed("strong", true, 0, false)
local s3 = C.knockSpeed("strong", false, 0.9, false)
local s4 = C.knockSpeed("strong", false, 0, true)
check(math.abs(s2 - s1 * 1.5) < 1e-6, "разбег толкает на 50% сильнее")
check(s3 < s1 * 0.11, "голем почти не сдвигается")
check(math.abs(s4 - s1 * 0.3) < 1e-6, "блок оставляет 30% тычка")
-- Дальность полёта примерно 1,5 / 3 / 6 стадов, как в дизайне
for kind, expect in pairs({ weak = 1.8, medium = 3.24, strong = 5.76 }) do
	local side = C.knockSpeed(kind, false, 0, false)
	check(math.abs(side * H.knock.duration - expect) < 0.01, "дальность тычка " .. kind)
end

-- Блок: спереди режет 60%, сзади не работает, сильный удар пробивает и оглушает
check(C.inFront(0, -1, 0, -5), "атакующий прямо спереди")
check(not C.inFront(0, -1, 0, 5), "атакующий сзади")
local dmg, held, stun = C.applyBlock(10, "light", true, true)
check(dmg == 4 and held and stun == 0, "блок держит обычный удар")
dmg, held, stun = C.applyBlock(10, "light", true, false)
check(dmg == 10 and not held, "удар в спину блок не держит")
dmg, held, stun = C.applyBlock(26, "heavy", true, true)
check(dmg == 26 and not held and stun == H.block.breakStun, "сильный удар пробивает блок")

-- Неуязвимость к тому же бойцу после попадания
check(C.canHitAgain(nil, 5), "первое попадание")
check(not C.canHitAgain(5, 5.2), "слишком рано")
check(C.canHitAgain(5, 5 + H.hitImmunity + 1e-9), "уже можно")
-- Серия не упирается в неуязвимость: удар длиннее окна неуязвимости
-- самый быстрый взмах: класс и все предметы на скорость удара вместе
local fastest = 1
for _, id in ipairs(Config.HeroClasses.order) do
	fastest = math.min(fastest, Config.HeroClasses[id].attackSpeed or 1)
end
local items = 1
for _, it in ipairs(Config.Goblin and Config.Goblin.items or {}) do
	if it.attackSpeed then
		items *= it.attackSpeed
	end
end
check(H.light.time * fastest * items >= H.hitImmunity, string.format("самый быстрый взмах (%.2f с) не короче неуязвимости", H.light.time * fastest * items))

-- Возрождение: 8 с на 1 ходу, +6 за ход, вне матча 5 с
check(C.respawnDelay(1) == 8 and C.respawnDelay(5) == 32 and C.respawnDelay(nil) == H.lobbyRespawn, "время возрождения")

if failed == 0 then
	print("правила боя героя соблюдены")
else
	print("ошибок: " .. failed)
end
