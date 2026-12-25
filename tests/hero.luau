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

-- Отменённый замах не сдвигает серию: после отмены второго удара снова идёт второй, как на сервере
local series = C.newSeries()
check(series.swing(10) == 1 and series.swing(10.45) == 2, "серия считает удары")
series.cancel(10.45)
check(series.swing(10.8) == 2, "отменённый удар не засчитан")
series.cancel(10.45)
check(series.swing(11.25) == 3, "поздняя отмена старого замаха новый удар не трогает")
series.cancel(11.25)
check(series.swing(11.25 + H.light.comboWindow) == 1, "после отмены пауза считается от прошлого настоящего удара")

-- Урон: третий удар 150%, в падении +50% и признак крита
check(C.damage(12, "light", 1, false) == 12, "обычный удар 12")
check(C.damage(12, "light", 3, false) == 18, "третий удар 18")
check(H.heavy == nil, "«Сильного удара» у героя нет")
local d, crit = C.damage(12, "light", 1, true)
check(d == 18 and crit, "удар в падении 18 и крит")

-- Тычок: сила по виду удара, разбег +50%, вес и блок режут
check(C.knockKind("light", 1) == "weak" and C.knockKind("light", 3) == "medium", "сила тычка по удару")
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

-- Блок: спереди режет 60%, сзади не работает, тяжёлый удар существа пробивает и оглушает
check(C.inFront(0, -1, 0, -5), "атакующий прямо спереди")
check(not C.inFront(0, -1, 0, 5), "атакующий сзади")

-- Взгляд героя приходит с ударом; мусор вместо него не проходит
local function faces(sent, x, z)
	local a, b = C.facing(sent, 0, -1)
	return math.abs(a - x) < 1e-6 and math.abs(b - z) < 1e-6
end
check(faces({ 0, 1 }, 0, 1), "взгляд из удара")
check(faces({ 0.6, 0.6 }, math.sqrt(0.5), math.sqrt(0.5)), "взгляд всегда единичный")
for name, bad in pairs({ ["ничего"] = false, ["строка"] = "x", ["пусто"] = {}, ["строки"] = { "0", "1" }, ["ноль"] = { 0, 0 }, ["длинный"] = { 9, 0 },
	["NaN"] = { 0 / 0, 1 }, ["бесконечность"] = { math.huge, 0 } }) do
	check(faces(bad, 0, -1), "вместо взгляда " .. name .. ": берём взгляд сервера")
end
local dmg, held, stun = C.applyBlock(10, "light", true, true)
check(dmg == 4 and held and stun == 0, "блок держит обычный удар")
dmg, held, stun = C.applyBlock(10, "light", true, false)
check(dmg == 10 and not held, "удар в спину блок не держит")
dmg, held, stun = C.applyBlock(26, "heavy", true, true)
check(dmg == 26 and not held and stun == H.block.breakStun, "тяжёлый удар пробивает блок")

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

-- Палец, зажавший «Удар», ведёт камеру, как обычный свайп
local sy, sp = C.attackSwipe({ X = 20, Y = -10 })
check(sy > 0 and sp > 0, "свайп вправо-вверх — камера сразу вправо и вверх")
local s0, p0 = C.attackSwipe({ X = 0, Y = 0 })
check(s0 == 0 and p0 == 0, "палец стоит — камера стоит, где бы он ни был")
local there, back = C.attackSwipe({ X = 80, Y = 0 }), C.attackSwipe({ X = -80, Y = 0 })
check(there + back == 0, "провёл и вернул палец — камера смотрит туда же, откуда начала")
check(C.attackSwipe({ X = 180, Y = 0 }) >= 180, "свайп на 180 пикселей разворачивает камеру назад: резко")
local E = C.AttackEdge
check(C.attackEdge(E.zone) == 0 and C.attackEdge(300) == 0, "вдали от края экрана камера сама не крутится")
check(C.attackEdge(E.zone * 0.75) > 0 and C.attackEdge(E.zone * 0.75) < E.speed, "у края поворот начинается плавно")
check(C.attackEdge(0) == E.speed and C.attackEdge(-20) == E.speed, "у самого края — полная скорость, не больше")
check(C.AttackHold >= 0.15 and C.AttackHold <= 0.35, "«Удар» зажат дольше 0,15–0,35 с — автоатака")
check(C.isTap(0.12, 3) and 0.12 < C.AttackHold, "короткий тап по «Удару» не включает автоатаку — это обычный удар")

if failed == 0 then
	print("правила боя героя соблюдены")
else
	error("hero: ошибок " .. failed)
end
