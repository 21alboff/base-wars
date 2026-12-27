-- Кроны не закрывают бой: место у арен и прозрачность. Запуск: luau tests/canopy.luau
local Rules = require("../src/shared/CanopyRules")
local function v(x, y, z) return { X = x, Y = y, Z = z } end

local camps = { { x = 0, z = 0 }, { x = 100, z = 0 } }
assert(Rules.room(30, 0, camps) == 30 - Rules.ArenaView and Rules.room(95, 0, camps) < 0, "место до ближайшей арены")
assert(Rules.start("Green_Olive_2") == 0.1 and Rules.start("Green_OliveFar") == 0.1, "олива")
assert(Rules.start("Green_Pine") == 0.38 and Rules.start("Green_PineFar") == 0.38 and Rules.start("Green_Cypress") == 0, "сосна и кипарис")

-- олива 25 × 17 × 25, центр детали в нуле, земля на -8,5; герой ростом до -5,5
local size, start = v(25, 17, 25), 0.1
assert(Rules.hide(size, start, v(0, 2, 0), v(0, -5.5, 12)) == Rules.Inside, "камера в кроне")
assert(Rules.hide(size, start, v(0, 0, 20), v(0, -5.5, -20)) == Rules.Between, "крона между камерой и героем")
assert(Rules.hide(size, start, v(30, 0, 20), v(30, -5.5, -20)) == 0, "дерево сбоку остаётся целым")
assert(Rules.hide(size, start, v(0, 0, 60), v(0, -5.5, 45)) == 0, "дерево далеко за героем остаётся целым")
assert(Rules.hide(size, start, v(0, 0, 34), v(0, -5.5, 21)) == Rules.Between, "крона сразу за героем закрывает врага")
assert(Rules.hide(size, start, v(0, 0, -20), v(0, -5.5, -33)) == 0, "дерево за спиной камеры не трогаем")
-- сосна: под высокой кроной героя видно
assert(Rules.hide(v(25, 26, 25), 0.38, v(6, -9.5, 24), v(6, -10, 13.5)) == 0, "под кроной сосны вид открыт")
assert(Rules.hide(size, start, v(40, 0, 0), v(40, 0, 0)) == 0, "камера в самом герое")

-- башня мельницы 14 × 32 × 14, центр в нуле, земля на -16
local mill = v(14, 32, 14)
assert(Rules.hideBox(mill, v(0, -6, 20), v(0, -13, -10)) == Rules.BlockBetween, "мельница между камерой и героем")
assert(Rules.hideBox(mill, v(0, 0, 3), v(0, -13, -10)) == Rules.Inside, "камера в мельнице")
assert(Rules.hideBox(mill, v(20, -6, 20), v(20, -13, -10)) == 0, "мельница сбоку целая")
assert(Rules.hideBox(mill, v(0, -6, 34), v(0, -13, 20)) == 0, "мельница позади героя целая")
assert(Rules.hideBox(mill, v(0, -6, -20), v(0, -13, -33)) == 0, "мельница за спиной камеры целая")
assert(Rules.hideBox(v(4, 8, 3), v(0, 12, 14), v(0, -1, -30)) == 0 and Rules.hideBox(v(4, 8, 3), v(0, 3, 14), v(0, -1, -30)) > 0, "поверх камня видно, сквозь камень нет")

-- исполин 11,6 × 13,4 × 6,4: камера внутри, у самой туши и в стороне
local giant = v(11.6, 13.4, 6.4)
assert(Rules.inBox(giant, v(0, 3, 0), Rules.UnitIn) and Rules.inBox(giant, v(0, 3, 4), Rules.UnitIn), "камера в исполине")
assert(not Rules.inBox(giant, v(0, 3, 5), Rules.UnitIn) and Rules.inBox(giant, v(0, 3, 5), Rules.UnitOut), "на границе не мигает")
assert(not Rules.inBox(giant, v(0, 3, 12), Rules.UnitOut), "боец рядом с камерой целый")
assert(Rules.limb("Midnight_Cavalry_3", "RightHand", 10) > Rules.limb("Midnight_Cavalry_3", "LeftHand", 10), "молот больше кисти")
assert(Rules.limb("Temple_Cavalry_3", "RightHand", 10) == Rules.Limb * 10 and Rules.limb(nil, "Head", 10) == Rules.Limb * 10, "обычная рука")
print("кроны и постройки: бой виден")
