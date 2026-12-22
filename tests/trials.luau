-- Проверка правил Коридора испытаний без Studio: luau tests/trials.luau
local Config = require("../src/shared/Config")
local Rules = require("../src/shared/TrialRules")
local Schema = require("../src/shared/ProfileSchema")
local Combat = require("../src/shared/HeroCombat").new(Config)
local H = Config.Hero

local failed = 0
local function check(ok, text)
	if not ok then
		failed += 1
		print("ОШИБКА: " .. text)
	end
end

-- Оружие: урон растёт с уровнем, прокачка переходит на следующий уровень
local NOW = 20000 * 86400 + 100
check(Rules.weaponDamage(1) == 10 and Rules.weaponDamage(2) == 14, "урон 10 и 14")
check(Rules.weaponDamage(3, true) == 2 * Rules.weaponDamage(3), "сила ×2 удваивает урон")
check(#Rules.Weapons == #Rules.Levels, "залов столько же, сколько уровней оружия")
local t = Schema.defaults().trials
local need = Rules.weaponNeed(1)
check(Rules.addXp(t, need - 1) == 0 and t.weapon == 1, "не хватает одного опыта")
check(Rules.addXp(t, 1) == 1 and t.weapon == 2 and t.weaponXp == 0, "второй уровень")
check(Rules.addXp(t, 0 / 0) == 0 and Rules.addXp(t, math.huge) == 0 and Rules.addXp(t, -5) == 0, "плохой опыт отклонён")
Rules.addXp(t, 1e9)
check(t.weapon == Rules.MaxWeapon and t.weaponXp == 0 and Rules.weaponNeed(t.weapon) == nil, "последний уровень")

-- Манекен: ступени, усталость, точильный камень
t = Schema.defaults().trials
Rules.hitDummy(t, "light", 1, NOW)
Rules.hitDummy(t, "light", 3, NOW)
Rules.hitDummy(t, "heavy", 0, NOW)
check(t.weaponXp == 6, "обычный 1, третий удар 2, сильный 3")
t.dummy = 3
Rules.hitDummy(t, "light", 1, NOW)
check(t.weaponXp == 10, "манекен ×4")
t.stones = 1
local hit = Rules.hitDummy(t, "light", 1, NOW)
check(hit.stone and t.stones == 0 and t.weaponXp == 18, "камень включился с первого удара и удвоил")
Rules.hitDummy(t, "light", 1, NOW + Rules.STONE_SECONDS)
check(t.weaponXp == 22, "камень кончился")
t.dayXp = Rules.FULL_MINUTES * Rules.XP_PER_MINUTE
Rules.hitDummy(t, "light", 1, NOW + 2 * Rules.STONE_SECONDS)
check(t.weaponXp == 23 and Rules.isTired(t, NOW), "усталый манекен качает вчетверо слабее")
check(not Rules.isTired(t, NOW + 86400), "на следующий день манекен отдохнул")
check(Rules.isTired((function() t.dayXp = 1e6; return t end)(), NOW - 5 * 86400), "часы назад счётчик не сбрасывают")
t = Schema.defaults().trials
t.weapon, t.stones = Rules.MaxWeapon, 2
Rules.hitDummy(t, "light", 1, NOW)
check(t.stones == 2, "на последнем уровне камень не тратится")

-- Эликсир только в новом зале
t = Schema.defaults().trials
t.elixirs = 2
check(Rules.elixirBonus(t, 1) == Rules.ELIXIR_SECONDS and t.elixirs == 2, "до начала боя эликсир не тратится")
check(Rules.useElixir(t, 1) == Rules.ELIXIR_SECONDS and t.elixirs == 1, "эликсир выпит в новом зале")
t.best["1"] = 20
check(Rules.useElixir(t, 1) == 0 and t.elixirs == 1, "в пройденном зале эликсир не тратится")

-- Победы: печати, облик, следующий зал, предел повторов на день
local p = Schema.defaults()
check(Rules.canStart(p.trials, 1) and not Rules.canStart(p.trials, 2), "сначала открыт только 1 зал")
local r = Rules.recordWin(p.trials, 1, 23.44, p.unlocks.unitSkins, "Kingdom", NOW)
check(r.first and r.seals == Rules.Levels[1].seals and r.skin == "Kingdom.Spear.wolfhide", "первая победа: печати и облик")
check(r.opened == 2 and Rules.canStart(p.trials, 2) and p.trials.best["1"] == 23.4, "открыт 2 зал, время записано")
r = Rules.recordWin(p.trials, 1, 20, p.unlocks.unitSkins, "Midnight", NOW)
check(not r.first and r.record and r.seals == Rules.Levels[1].repeatSeals and r.skin == "Midnight.Spear.wolfhide", "повтор")
local sum = r.seals
for _ = 1, 100 do
	r = Rules.recordWin(p.trials, 1, 30, p.unlocks.unitSkins, "Kingdom", NOW)
	sum += r.seals
end
check(sum == Rules.REPEAT_CAP and r.capped, "за повторы не больше " .. Rules.REPEAT_CAP .. " в день")
check(Rules.recordWin(p.trials, 1, 30, p.unlocks.unitSkins, "Kingdom", NOW + 86400).seals > 0, "на следующий день снова")

-- Все залы описаны полностью
local skins = {}
for i, def in ipairs(Rules.Levels) do
	check(def.name and def.time and def.work and def.seals and def.repeatSeals and def.skin and def.tip, "зал " .. i .. " описан")
	for _, e in ipairs(def.pack) do
		check(Rules.Monsters[e[1]] ~= nil, "зал " .. i .. ": существо " .. tostring(e[1]))
		check(math.abs(e[2]) <= 14 and math.abs(e[3]) <= 24, "зал " .. i .. ": существо внутри зала")
	end
	check(utf8.len(def.tip) <= 120, "подсказка зала " .. i .. " короче 120 знаков")
	check(Config.Classes[def.skin.class] ~= nil, "зал " .. i .. ": класс облика существует")
	local id = Rules.skinId(i, "Kingdom")
	check(not skins[id], "зал " .. i .. ": облик не повторяется")
	skins[id] = true
	local hp = 0
	for _, v in ipairs(Rules.packHp(i)) do
		hp += v
	end
	check(math.abs(hp - Rules.hallHp(i)) <= #def.pack, "зал " .. i .. ": здоровье стаи сходится")
end

-- Баланс. Мера — доля времени, в которую надо попадать, чтобы успеть до ярости. Приёмы поднимают предел:
-- open — во сколько раз безошибочный бой эффективнее ударов по столбу (открытый голем, оглушённый кабан, стая).
-- Прыжки (урон в падении) дают ещё около ×1,2.
local OPEN = { 1, 1.2, 1.05, 1.3, 1.27, 1, 1.3, 1.35, 1.35, 1.1 }
print("Зал | здоровье | время | нужно попадать | на уровень ниже | ниже, но сила ×2 | на 2 ниже и ×2")
for i, def in ipairs(Rules.Levels) do
	local series = 0
	for c = 1, 3 do
		series += Combat.damage(Rules.weaponDamage(i), "light", c)
	end
	local function part(level, power2)
		local share = Rules.weaponDamage(math.max(1, level), power2) / Rules.weaponDamage(i) * Rules.levelShare(math.max(1, level), i)
		return Rules.hallHp(i) / (series / (3 * H.light.time) * def.time * share)
	end
	print(string.format("%2d | %5d | %3d | %.2f | %.2f | %.2f | %.2f", i, Rules.hallHp(i), def.time, part(i), part(i - 1), part(i - 1, true), part(i - 2, true)))
	local best = 0.95 * OPEN[i] * 1.2
	check(part(i) <= 0.62, "зал " .. i .. " проходим оружием своего уровня")
	if i > 1 then
		check(part(i - 1) > best * 0.9, "зал " .. i .. " не пройти оружием на уровень ниже")
		check(part(i - 1, true) < 0.95, "зал " .. i .. " проходим с силой ×2 на уровень ниже")
	end
	if i > 2 then
		check(part(i - 2, true) > best, "сила ×2 не заменяет два уровня в зале " .. i)
	end
end

if failed == 0 then
	print("Коридор испытаний: все проверки пройдены")
else
	print("Коридор испытаний: ошибок " .. failed)
	error("есть ошибки")
end
