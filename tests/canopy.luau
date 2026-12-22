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
print("кроны: бой виден")
