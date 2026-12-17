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

-- Спринт на телефоне: палец ушёл от точки нажатия дальше радиуса × touchPull в любую сторону
local r = C.stickRadius(640, 360)
local far = r * H.sprint.touchPull + 2
check(r >= 45 and r <= 90, "радиус джойстика в разумных пределах")
check(not C.touchSprint({ X = 0, Y = -r * 0.8 }, r, false), "палец внутри джойстика — шаг")
check(C.touchSprint({ X = 0, Y = -far }, r, false), "вверх за край — бег")
check(C.touchSprint({ X = far, Y = 0 }, r, false), "вправо за край — бег")
check(C.touchSprint({ X = -far * 0.71, Y = far * 0.71 }, r, false), "влево-вниз за край — бег")
local mid = r * (H.sprint.touchPull + H.sprint.touchRelease) / 2
check(not C.touchSprint({ X = mid, Y = 0 }, r, false) and C.touchSprint({ X = mid, Y = 0 }, r, true),
	"на границе бег не мигает: начинается дальше, а заканчивается ближе")
check(not C.touchSprint({ X = r, Y = 0 }, r, true), "вернул палец к джойстику — снова шаг")

-- Автоатака на телефоне: двойной тап с удержанием второго касания
local tap = { endedAt = 10, x = 500, y = 150, duration = 0.12, moved = 3 }
check(C.startsAutoAttack(tap, 10.2, 510, 160), "двойной тап рядом и быстро — автоатака")
check(C.startsAutoAttack(tap, 10.25, 540, 170), "второй тап в 45 px и через 0,25 с — ещё автоатака")
check(not C.startsAutoAttack(nil, 10.2, 510, 160), "одиночное касание — не автоатака")
check(not C.startsAutoAttack(tap, 10.8, 510, 160), "второй тап слишком поздно — не автоатака")
check(not C.startsAutoAttack(tap, 10.2, 700, 160), "второй тап далеко от первого — не автоатака")
check(not C.startsAutoAttack({ endedAt = 10, x = 500, y = 150, duration = 0.8, moved = 3 }, 10.2, 500, 150),
	"первое касание было удержанием, а не тапом — не автоатака")
check(not C.startsAutoAttack({ endedAt = 10, x = 500, y = 150, duration = 0.1, moved = 90 }, 10.2, 500, 150),
	"первое касание было поворотом камеры — не автоатака")
check(not C.startsAutoAttack(tap, 10.35, 510, 160), "пауза между тапами больше 0,28 с — не автоатака")
check(not C.startsAutoAttack(tap, 10.2, 560, 150), "второй тап в 60 px от первого — не автоатака")
check(not C.startsAutoAttack({ endedAt = 10, x = 500, y = 150, duration = 0.25, moved = 3 }, 10.2, 500, 150),
	"первое касание дольше 0,2 с — не тап")
check(C.DoubleTap.hold > 0.1 and C.DoubleTap.hold < 0.2, "первый удар автоатаки — после короткого удержания")

-- «Удар» вместо правого джойстика: палец, отведённый от места нажатия, поворачивает камеру
local S = C.AttackStick
local y0, p0 = C.attackStick({ X = S.dead - 2, Y = -(S.dead - 2) })
check(y0 == 0 and p0 == 0, "палец у места нажатия — камера стоит (мёртвая зона)")
local yR = C.attackStick({ X = 60, Y = 0 })
local yL = C.attackStick({ X = -60, Y = 0 })
check(yR > 0 and yL < 0 and math.abs(yR + yL) < 1e-6, "вправо — поворот вправо, влево — влево, одинаково")
local yFar = C.attackStick({ X = 400, Y = 0 })
check(yFar == S.yaw and yR < yFar, "чем дальше палец, тем быстрее, но не быстрее предела")
local _, pUp = C.attackStick({ X = 0, Y = -60 })
local _, pDown = C.attackStick({ X = 0, Y = 60 })
check(pUp > 0 and pDown < 0, "палец вверх — взгляд вверх, вниз — вниз")
local sy, sp = C.attackSwipe({ X = 20, Y = -10 })
check(sy > 0 and sp > 0, "свайп вправо-вверх — камера сразу вправо и вверх")
check(C.attackSwipe({ X = 100, Y = 0 }) >= 40, "свайп на 100 пикселей — поворот не меньше 40°: резко")
check(C.AttackStick.yaw >= 300, "держишь палец в стороне — поворот не медленнее 300°/с")
check(C.AttackHold >= 0.15 and C.AttackHold <= 0.35, "«Удар» зажат дольше 0,15–0,35 с — автоатака")
check(C.isTap(0.12, 3) and 0.12 < C.AttackHold, "короткий тап по «Удару» не включает автоатаку — это обычный удар")

if failed == 0 then
	print("правила боя героя соблюдены")
else
	print("ошибок: " .. failed)
end
