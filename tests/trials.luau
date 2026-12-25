-- Проверка правил Арены без Studio: luau tests/trials.luau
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
check(Rules.addXp(t, 1) == 1 and t.weapon == 2 and t.weaponWork == 0, "второй уровень")
check(Rules.addXp(t, 0 / 0) == 0 and Rules.addXp(t, math.huge) == 0 and Rules.addXp(t, -5) == 0, "плохой опыт отклонён")
Rules.addXp(t, 1e9)
check(t.weapon == Rules.MaxWeapon and t.weaponWork == 0 and Rules.weaponNeed(t.weapon) == nil, "последний уровень")

-- Манекен: весь урон идёт в прокачку, ступени и точильный камень умножают его
t = Schema.defaults().trials
Rules.hitDummy(t, 10, NOW)
Rules.hitDummy(t, 15, NOW)
check(t.weaponWork == 25, "урон засчитан как есть")
t.dummy = 3
check(Rules.hitDummy(t, 10, NOW).counted == 40 and t.weaponWork == 65, "манекен ×4")
t.stones = 1
local hit = Rules.hitDummy(t, 10, NOW)
check(hit.stone and hit.counted == 80 and t.stones == 0 and t.weaponWork == 145, "камень включился с первого удара и удвоил")
Rules.hitDummy(t, 10, NOW + Rules.STONE_SECONDS)
check(t.weaponWork == 185, "камень кончился")
t = Schema.defaults().trials
t.weapon, t.stones = Rules.MaxWeapon, 2
Rules.hitDummy(t, 10, NOW)
check(t.stones == 2 and t.weaponWork == 0, "на последнем уровне камень не тратится")

-- Темп: сколько минут бить манекен до следующего уровня и до последнего
print("Уровень | урон | урона до следующего | минут на ×1 | минут на ×10")
local minutes, total = 0, 0
for i, w in ipairs(Rules.Weapons) do
	local m = w.need and w.need / (155 * Rules.weaponDamage(i)) or 0
	print(string.format("%2d %s | %d | %s | %.1f | %.1f", i, w.name, Rules.weaponDamage(i), tostring(w.need or "последний"), m, m / 10))
	check((w.need == nil) == (i == Rules.MaxWeapon) and (w.need == nil or m > minutes), "уровень " .. i .. ": каждый следующий дольше")
	minutes = m
	total += m
end
check(total > 400 and total < 700, "весь путь на простом манекене около девяти часов")

-- Вид оружия: любой из открытых, на урон не влияет
t = Schema.defaults().trials
t.weapon = 4
check(Rules.weaponLook(t) == 4 and Rules.setLook(t, 2) and Rules.weaponLook(t) == 2, "выбран вид второго уровня")
for _, bad in ipairs({ 5, -1, 1.5, 0 / 0, math.huge, "2" }) do
	check(not Rules.setLook(t, bad) and t.look == 2, "вид не принят: " .. tostring(bad))
end
check(Rules.setLook(t, 0) and Rules.weaponLook(t) == 4, "0: вид своего уровня")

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
check(p.trials.weaponWork == 0 and r.ups == nil, "за босса оружие не растёт")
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

-- Награда за босса растёт с уровнем
for i = 2, #Rules.Levels do
	check(Rules.Levels[i].seals > Rules.Levels[i - 1].seals and Rules.Levels[i].repeatSeals > Rules.Levels[i - 1].repeatSeals, "зал " .. i .. ": награда больше прежней")
end

-- Все залы описаны полностью
local skins = {}
for i, def in ipairs(Rules.Levels) do
	check(def.name and def.time and def.work and def.seals and def.repeatSeals and def.skin and def.tip, "зал " .. i .. " описан")
	for _, e in ipairs(def.pack) do
		check(Rules.Monsters[e[1]] ~= nil, "зал " .. i .. ": существо " .. tostring(e[1]))
		check(math.abs(e[2]) <= 14 and math.abs(e[3]) <= 24, "зал " .. i .. ": существо внутри зала")
	end
	check(def.fell and def.slow and utf8.len(def.fell) <= 60 and utf8.len(def.slow) <= 60, "зал " .. i .. ": советы после поражения короткие")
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
	print("Арена: все проверки пройдены")
else
	print("Арена: ошибок " .. failed)
	error("есть ошибки")
end
