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

-- Палка: урон растёт с уровнем, опыт переходит на следующий уровень
check(Rules.stickDamage(1) == 6 and Rules.stickDamage(5) == 14, "урон палки 6 на 1 уровне и 14 на 5")
check(Rules.stickNeed(1) == 20 and Rules.stickNeed(2) == 35, "опыт до 2 и 3 уровня")
local t = Schema.defaults().trials
check(Rules.addStickXp(t, 19) == 0 and t.stickLevel == 1 and t.stickXp == 19, "19 опыта: ещё 1 уровень")
check(Rules.addStickXp(t, 1) == 1 and t.stickLevel == 2 and t.stickXp == 0, "20 опыта: 2 уровень")
check(Rules.addStickXp(t, 100) == 2 and t.stickLevel == 4 and t.stickXp == 15, "100 опыта сразу: два уровня и остаток")
check(Rules.addStickXp(t, -5) == 0 and Rules.addStickXp(t, 0 / 0) == 0, "отрицательный и NaN опыт не принимаются")
local top = { stickLevel = Rules.Stick.maxLevel, stickXp = 0 }
check(Rules.addStickXp(top, 1000) == 0 and top.stickLevel == Rules.Stick.maxLevel and top.stickXp == 0, "палка на пределе не растёт")

-- Манекен: обычный удар 1, третий удар серии 2, сильный 3
check(Rules.dummyXp("light", 1) == 1 and Rules.dummyXp("light", 3) == 2 and Rules.dummyXp("heavy", 0) == 3, "опыт с манекена")

-- Уровни: открыт только первый, победа открывает следующий, облик и Знаки один раз
local p = Schema.defaults()
check(Rules.canStart(p.trials, 1) and not Rules.canStart(p.trials, 2), "у новичка открыт только 1 уровень")
check(not Rules.canStart(p.trials, 0) and not Rules.canStart(p.trials, 99), "несуществующие уровни не начать")
local r = Rules.recordWin(p.trials, 1, 23.44, p.unlocks.unitSkins, "Kingdom")
check(r.first and r.marks == Rules.Levels[1].marks, "первая победа: Знаки за первую победу")
check(r.skin == "Kingdom.Spear.wolfhide" and p.unlocks.unitSkins["Kingdom.Spear.wolfhide"], "первая победа открывает облик")
check(r.opened == 2 and p.trials.reached == 2 and Rules.canStart(p.trials, 2), "победа открывает 2 уровень")
check(p.trials.best["1"] == 23.4, "лучшее время записано")
local r2 = Rules.recordWin(p.trials, 1, 30, p.unlocks.unitSkins, "Kingdom")
check(not r2.first and r2.marks == Rules.Levels[1].repeatMarks and r2.skin == nil and not r2.record, "повтор: мало Знаков, облик не дублируется")
check(r2.opened == nil and p.trials.reached == 2, "повтор старого уровня не сдвигает прогресс")
local r3 = Rules.recordWin(p.trials, 1, 20, p.unlocks.unitSkins, "Midnight")
check(r3.record and p.trials.best["1"] == 20, "новый рекорд")
check(r3.skin == "Midnight.Spear.wolfhide", "за другую расу свой облик")
for kind in pairs(p.unlocks) do
	check(Schema.UnlockKinds[kind], "в профиле нет лишних видов обликов: " .. kind)
end

-- Все уровни описаны полностью, существа есть, подсказки короткие (влезают на экран телефона)
for i, def in ipairs(Rules.Levels) do
	check(def.name and def.rec and def.time and def.marks and def.repeatMarks and def.skin and def.tip, "уровень " .. i .. " описан")
	check(#def.pack > 0, "в уровне " .. i .. " есть существа")
	for _, e in ipairs(def.pack) do
		check(Rules.Monsters[e[1]] ~= nil, "уровень " .. i .. ": существо " .. tostring(e[1]))
		check(math.abs(e[2]) <= 14 and math.abs(e[3]) <= 24, "уровень " .. i .. ": существо внутри зала")
	end
	check(utf8.len(def.tip) <= 120, "подсказка уровня " .. i .. " короче 120 знаков")
	check(Config.Classes[def.skin.class] ~= nil, "уровень " .. i .. ": класс облика существует")
	if i > 1 then
		check(def.rec >= Rules.Levels[i - 1].rec, "рекомендуемая сила не падает к уровню " .. i)
	end
end

-- Баланс: на рекомендуемой силе палки уровень проходится с запасом, на 3 ниже — уже нет.
-- Урон в секунду: серия из трёх ударов (1 + 1 + 1.5) за 3 взмаха, герой бьёт половину времени (уворачивается).
-- Открытый голем и оглушённый кабан получают больше урона — это запас для того, кто играет по механике.
local UPTIME = 0.5
local function dps(stickLevel)
	local base = Rules.stickDamage(stickLevel)
	local series = Combat.damage(base, "light", 1) + Combat.damage(base, "light", 2) + Combat.damage(base, "light", 3)
	return series / (3 * H.light.time) * UPTIME
end
print("Уровень | сила | здоровье | время | запас на рек. силе | на 3 ниже")
for i, def in ipairs(Rules.Levels) do
	local hp = 0
	for _, e in ipairs(def.pack) do
		hp += Rules.Monsters[e[1]].hp
	end
	local need = hp / def.time
	local atRec = dps(def.rec) / need
	local below = dps(math.max(1, def.rec - 3)) / need
	print(string.format("%d %-16s | %2d | %5d | %3d с | ×%.2f | ×%.2f", i, def.name, def.rec, hp, def.time, atRec, below))
	check(atRec >= 1.1, "уровень " .. i .. " проходим на рекомендуемой силе")
	if def.rec > 3 then
		check(below < 1.0, "уровень " .. i .. " не проходится на палке на 3 слабее")
	end
end

-- Сколько ударов по манекену до рекомендуемой силы последнего уровня (при 1.2 опыта за удар в среднем)
local xp = 0
for lv = 1, Rules.Levels[#Rules.Levels].rec - 1 do
	xp += Rules.stickNeed(lv)
end
local minutes = xp / 1.2 * H.light.time / 60
print(string.format("До силы %d: %d опыта, около %.1f мин. непрерывных ударов", Rules.Levels[#Rules.Levels].rec, xp, minutes))
check(minutes >= 3 and minutes <= 15, "прокачка до последнего уровня от 3 до 15 минут")

if failed == 0 then
	print("Коридор испытаний: все проверки пройдены")
else
	print("Коридор испытаний: ошибок " .. failed)
	error("есть ошибки")
end
