-- Проверка сохранения прогресса без Studio: luau tests/profile.luau
local Schema = require("../src/shared/ProfileSchema")
local SessionStore = require("../src/server/Profiles/SessionStore")

local failed = 0
local function check(ok, text)
	if not ok then
		failed += 1
		print("ОШИБКА: " .. text)
	end
end

-- Новый профиль и перевод старого
local d = Schema.defaults()
check(d.version == Schema.VERSION and d.currencies.seals == 0 and d.trials.weapon == 1 and d.shop.storage == 1, "профиль по умолчанию")
local old = { version = 1, currencies = { seals = 120 }, stats = { wins = 3 }, settings = { music = 0.1 }, future = { x = 1 } }
local m = Schema.migrate(old)
check(m.currencies.seals == 120 and m.currencies.marks == 0, "старые валюты сохранены, новые дописаны")
check(m.stats.wins == 3 and m.stats.matches == 0, "старая статистика сохранена")
check(m.settings.music == 0.1 and m.settings.sfx == Schema.Settings.sfx.default, "настройки дописаны")
check(m.future and m.future.x == 1, "неизвестные поля от новой версии не стираются")
check(type(m.unlocks.unitSkins) == "table" and type(m.base.residents) == "table", "облики и база дописаны")
local broken = Schema.migrate({ currencies = "мусор" })
check(type(broken.currencies) == "table" and broken.currencies.seals == 0, "испорченное поле заменено")
check(Schema.migrate(nil).version == Schema.VERSION, "пустые данные дают новый профиль")

-- Версия 1 -> 2: палка стала оружием, Знаки обменяны на печати, базы, которыми пользовались, остались
local v1 = Schema.migrate({ version = 1, currencies = { seals = 40, marks = 93 }, lastRace = "Temple",
	base = { race = "Pirates", built = { ["Midnight.mill"] = true } },
	trials = { stickLevel = 8, stickXp = 12, reached = 6, best = { ["6"] = 50 } } })
check(v1.version == Schema.VERSION and v1.currencies.seals == 133 and v1.currencies.marks == 0, "Знаки обменяны на печати 1 к 1")
check(v1.trials.weapon == 5 and v1.trials.stickLevel == nil and v1.trials.reached == 7, "сила палки 8 это оружие 5 уровня")
check(v1.base.owned.Temple and v1.base.owned.Pirates and v1.base.owned.Midnight, "прежние базы остались открыты")
v1 = Schema.migrate(v1)
check(v1.currencies.seals == 133 and v1.trials.weapon == 5, "повторная загрузка ничего не меняет")

-- Версия 2 -> 4: прокачка считается уроном; уровень и доля полоски остаются
local Rules = require("../src/shared/TrialRules")
for level = 1, Rules.MaxWeapon do
	local old = ({ 540, 1440, 2700, 4500, 7200, 10800, 16200, 23400, 32400 })[level] or 0
	local v2 = Schema.migrate({ version = 2, trials = { weapon = level, weaponXp = old / 2, dummy = 4, power2 = true, dayXp = 700 },
		shop = { deal = { day = 30000, id = "weapon", key = "weapon4" } } })
	local tr = v2.trials
	check(tr.weapon == level and tr.dummy == 4 and tr.power2 and tr.look == 0, "уровень и покупки на месте")
	check(math.abs(Rules.progress(tr) - (level < Rules.MaxWeapon and 0.5 or 0)) < 0.001, "полоска осталась на половине, уровень " .. level)
	check(v2.shop.deal.day == 0 and v2.shop.deal.id == "", "предложение на снятый товар выберется заново")
end
check(Schema.migrate({ version = 2, trials = { weapon = 3, weaponXp = 99999 } }).trials.weapon == 3, "лишняя прокачка не даёт уровень сама")
local v3 = Schema.migrate({ version = 3, trials = { weapon = 1, weaponXp = 2500 } }).trials
check(v3.weaponWork == 2500 and v3.weaponXp == 0, "урон в своём поле, старая сборка прочтёт ноль")
local moved = Schema.migrate({ version = 4, trials = { reached = 9, best = { ["6"] = 60, ["7"] = 70, ["8"] = 80 } } }).trials
check(moved.reached == 13 and moved.best["6"] == 60 and moved.best["11"] == 70 and moved.best["12"] == 80 and moved.best["7"] == nil and moved.best["8"] == nil,
	"рекорды переехали вместе с боссами: прежние VII–X теперь XI–XIV")
moved = Schema.migrate({ version = 4, trials = { reached = 10, best = { ["10"] = 99 } } }).trials
check(moved.reached == 14 and moved.best["14"] == 99, "король остался последним")
moved = Schema.migrate({ version = 4, trials = { reached = 9, best = { [7] = 70, ["8"] = 80, [8] = 75 } } }).trials
check(moved.best["11"] == 70 and moved.best["12"] == 75 and moved.best["7"] == nil and moved.best[7] == nil, "рекорд с числовым ключом едет вместе с боссом")
-- 6 -> 7: девятой аркой встал паладин тьмы
moved = Schema.migrate({ version = 6, trials = { reached = 13, best = { ["8"] = 80, ["9"] = 90, ["12"] = 120, ["13"] = 130 } } }).trials
check(moved.reached == 14 and moved.best["8"] == 80 and moved.best["9"] == nil and moved.best["10"] == 90 and moved.best["13"] == 120 and moved.best["14"] == 130, "рекорды города и дальше сдвинулись на арку")
moved = Schema.migrate({ version = 6, trials = { reached = 9, best = { ["8"] = 80 } } }).trials
check(moved.reached == 10 and Rules.canStart(moved, 10) and Rules.canStart(moved, 9) == not Rules.Levels[9].soon, "ходячий город остался открыт, паладин — когда готов")
moved = Schema.migrate({ version = 6, trials = { reached = 8, best = { ["7"] = 70 } } }).trials
check(moved.reached == 8 and Rules.nextHall(8) == (Rules.Levels[9].soon and 10 or 9), "после минотавра пока сразу город")
moved = Schema.migrate({ version = 5, trials = { reached = 5, best = { ["1"] = 10, ["2"] = 20, ["3"] = 30, ["4"] = 40 } } }).trials
check(moved.reached == 5 and moved.best["1"] == 10 and moved.best["2"] == nil and moved.best["3"] == nil and moved.best["4"] == nil,
	"у могильщика, труппы и йети рекордов ещё нет")
moved = Schema.migrate({ version = 7, trials = { reached = 6, best = { ["2"] = 20, ["3"] = 30, ["4"] = 40, ["5"] = 50 } } }).trials
check(moved.reached == 6 and moved.best["2"] == 20 and moved.best["3"] == nil and moved.best["4"] == nil and moved.best["5"] == 50, "рекорды волков стёрты, остальные целы")
for _, bad in ipairs({ "x", 0, 99 }) do
	moved = Schema.migrate({ version = 7, trials = { reached = bad, best = { ["3"] = 30, ["4"] = 40 } } }).trials
	check(moved.reached == 5 and moved.best["4"] == nil, "испорченный номер арки восстановлен до стирания рекордов")
end
moved = Schema.migrate({ version = 5, trials = { reached = 3, best = { ["1"] = 10 } } }).trials
check(moved.reached == 3 and Rules.canStart(moved, 2) and moved.best["3"] == nil, "кто прошёл дальше, может вернуться к могильщику")
check(Schema.migrate({ version = 4, trials = { reached = 7, best = { ["6"] = 60 } } }).trials.reached == 7, "после тролля дальше идёт робот")
local later = Schema.migrate({ version = 4, trials = { weapon = 1, weaponWork = 2500, weaponXp = 40 } }).trials
check(later.weaponWork == 2500 and later.weapon == 1, "удары, записанные старой сборкой, урон не портят")
local torn = Schema.migrate({ version = 4, trials = { weapon = "5", dummy = 2.5, look = "x" } }).trials
check(torn.weapon == 5 and torn.dummy == 2 and torn.look == 0 and Rules.dummyMult(torn) == 2, "испорченные поля приведены к целым")
check(Schema.MAX_WEAPON == Rules.MaxWeapon and Schema.MAX_DUMMY == #Rules.DummyMults, "границы те же, что в правилах")
torn = Schema.migrate({ version = Schema.VERSION, trials = { weapon = 99, dummy = 50, look = 98, weaponWork = -5 } }).trials
check(torn.weapon == 10 and torn.dummy == 6 and torn.look == 10 and torn.weaponWork == 0, "выше последнего уровня не бывает")
check(Schema.migrate({ version = Schema.VERSION + 1, trials = { weapon = 12 } }).trials.weapon == 12, "профиль новой версии не урезаем")
-- рекорды и дальняя арка (отчёт dot 310)
check(Schema.MAX_ARENA == #Rules.Levels, "арок столько же, сколько в правилах")
do
	local function arena(reached, best, version)
		return Schema.migrate({ version = version or Schema.VERSION, trials = { reached = reached, best = best } }).trials
	end
	local t = arena(4, { ["1"] = 12.5, ["2"] = "мусор", ["3"] = -1, ["4"] = 0 / 0, ["99"] = 5, ["1.5"] = 5, x = 5 })
	check(t.reached == 4 and t.best["1"] == 12.5 and next(t.best, "1") == nil, "негодные рекорды убраны, годный остался")
	check(Rules.recordWin(t, 2, 30, {}, "Kingdom", 1797242400).first and t.best["2"] == 30, "после чистки награда выдаётся")
	for _, bad in ipairs({ 0, -2, 99, 0 / 0, math.huge, "мусор", false }) do
		check(arena(bad, { ["1"] = 9, ["5"] = 20 }).reached == 6, "номер арки по рекордам вместо " .. tostring(bad))
		check(arena(bad, {}).reached == 1, "без рекордов открыта первая вместо " .. tostring(bad))
	end
	check(arena(1, { ["1"] = 9, ["5"] = 20 }).reached == 6, "номер меньше рекордов: открыта следующая после дальней победы")
	check(arena(1, { [tostring(Schema.MAX_ARENA)] = 20 }).reached == Schema.MAX_ARENA, "дальше последней арки не открываем")
	check(arena(3.5, {}).reached == 3 and arena("5", {}).reached == 5, "дробный и строковый номер приведены к целому")
	check(arena(Schema.MAX_ARENA, {}).reached == Schema.MAX_ARENA and arena(nil, nil).reached == 1, "последняя арка и пустой профиль")
	t = arena(20, { ["18"] = 40, wolves = { 1 } }, Schema.VERSION + 1)
	check(t.reached == 20 and t.best["18"] == 40 and t.best.wolves ~= nil, "Арену из новой версии не режем")
	check(Schema.isNewer({ version = Schema.VERSION + 1 }) and not Schema.isNewer({ version = Schema.VERSION }) and not Schema.isNewer({}), "профиль новее сервера")
end

-- Валюты
check(Schema.addCurrency(d, "seals", 50) == 50, "начислить печати")
check(Schema.addCurrency(d, "seals", -5) == nil and Schema.addCurrency(d, "seals", 1.5) == nil, "плохие суммы отклоняются")
check(Schema.addCurrency(d, "gems", 5) == nil, "неизвестная валюта отклоняется")
check(not Schema.spendCurrency(d, "seals", 51) and d.currencies.seals == 50, "не хватает: ничего не списано")
check(Schema.spendCurrency(d, "seals", 30) and d.currencies.seals == 20, "списание")
Schema.addCurrency(d, "seals", 1e9)
check(d.currencies.seals == Schema.Currencies.seals.max, "потолок валюты")

-- Облики
check(Schema.unlock(d, "banners", "lion"), "облик открыт")
check(not Schema.unlock(d, "banners", "lion"), "повторно не открывается")
check(not Schema.unlock(d, "weapons", "x"), "неизвестный вид обликов")
check(Schema.isUnlocked(d, "banners", "lion") and not Schema.isUnlocked(d, "banners", "wolf"), "проверка облика")

-- Настройки от клиента
check(Schema.cleanSetting("music", 5) == 1 and Schema.cleanSetting("music", -1) == 0, "громкость в пределах")
check(Schema.cleanSetting("music", "громко") == nil and Schema.cleanSetting("music", 0 / 0) == nil, "плохие значения")
check(Schema.cleanSetting("cameraShake", true) == true and Schema.cleanSetting("cameraShake", 1) == nil, "флажки")
check(Schema.defaults().settings.graphics == "auto" and Schema.cleanSetting("graphics", "light") == "light"
	and Schema.cleanSetting("graphics", "ultra") == nil and Schema.cleanSetting("graphics", true) == nil, "выбор графики")
check(Schema.cleanSetting("admin", true) == nil, "неизвестная настройка")

-- Матчи, день и неделя. 2026-12-14 (понедельник) 10:00 UTC
local MON = 1797242400
check(Schema.weekNumber(MON) == Schema.weekNumber(MON + 6 * 86400) and Schema.weekNumber(MON) + 1 == Schema.weekNumber(MON + 7 * 86400), "неделя с понедельника")
check(Schema.weekNumber(MON - 11 * 3600) == Schema.weekNumber(MON) - 1, "воскресенье ещё прошлая неделя")
local p = Schema.defaults()
local r = Schema.recordMatch(p, "win", "bot", MON)
check(r.firstOfDay and r.weekMatches == 1 and p.stats.wins == 1 and p.stats.botMatches == 1, "первый матч дня")
r = Schema.recordMatch(p, "lose", "pvp", MON + 60)
check(not r.firstOfDay and r.weekMatches == 2 and p.stats.pvpMatches == 1, "второй матч дня")
r = Schema.recordMatch(p, "left", "pvp", MON + 120)
check(r.weekMatches == 2 and p.stats.left == 1 and p.stats.matches == 2, "выход из матча не считается")
r = Schema.recordMatch(p, "draw", "bot", MON + 86400)
check(r.firstOfDay and r.weekMatches == 3, "новый день: снова первый матч")
p.rewards.weekClaimed["3"] = true
r = Schema.recordMatch(p, "win", "bot", MON + 7 * 86400)
check(r.weekMatches == 1 and next(p.rewards.weekClaimed) == nil, "новая неделя сбрасывает счётчик")

-- Покупки
local q = Schema.defaults()
Schema.addReceipt(q, "A")
check(Schema.hasReceipt(q, "A") and not Schema.hasReceipt(q, "B"), "покупка запомнена")
for i = 1, Schema.MAX_RECEIPTS + 5 do
	Schema.addReceipt(q, "r" .. i)
end
check(#q.purchases.receipts == Schema.MAX_RECEIPTS and not Schema.hasReceipt(q, "A"), "хранятся только последние покупки")
check(Schema.forClient(q).purchases == nil and q.purchases ~= nil, "клиенту без списка покупок")

-- Замок сессии
local clock = 1000
local mem = SessionStore.memoryStore()
local function server(job)
	return SessionStore.new({
		store = mem,
		jobId = job,
		now = function()
			return clock
		end,
		wait = function(s)
			clock += s
		end,
	})
end
local A, B = server("A"), server("B")

local st, data, sa = A:load("p_1")
check(st == "ok" and data == nil and sa, "новый игрок загружен")
local prof = Schema.migrate(data)
Schema.addCurrency(prof, "seals", 10)
check(A:save("p_1", sa, prof, false) == "ok", "автосохранение")

-- Второй сервер ждёт, пока первый держит профиль, а свежую метку не забирает никогда (отчёт dot 60):
-- первый сервер в это время начислил награду и должен её записать
local start = clock
local st2, why = B:load("p_1")
check(st2 == "busy" and type(why) == "string", "второй сервер не забрал свежую метку: " .. tostring(st2))
check(clock - start >= (B.loadAttempts - 1) * B.lockWait, "второй сервер сначала ждал")
Schema.addCurrency(prof, "seals", 130)
check(A:save("p_1", sa, prof, false) == "ok", "первый сервер записал награду, пока второй ждал")
check(A:save("p_1", sa, prof, true) == "ok", "первый отпустил профиль (игрок ушёл)")
local st2b, data2, sb = B:load("p_1")
check(st2b == "ok" and data2.currencies.seals == 140, "второй сервер получил награду первого")
check(B:save("p_1", sb, data2, true) == "ok", "второй отпускает профиль")

-- Первый упал, не отпустив профиль: второй дождётся, пока метка станет брошенной, и заберёт
local _, _, sDead = A:load("p_9")
clock += A.lockStale - 20 -- метке почти 3 минуты
start = clock
local st9 = B:load("p_9")
check(st9 == "ok" and clock - start <= 30, "метка устарела во время ожидания: профиль забран")
check(A:save("p_9", sDead, {}, false) == "lost", "упавший сервер не перезапишет")

-- Обычный переход: первый отпустил, второй загрузил сразу
local s3, d3, sc = A:load("p_1")
start = clock
check(s3 == "ok" and clock == start and d3.currencies.seals == 140, "свободный профиль грузится без ожидания")
Schema.addCurrency(d3, "seals", 5)
check(A:save("p_1", sc, d3, true) == "ok", "выход игрока")
local _, d4 = B:load("p_1")
check(d4.currencies.seals == 145, "на другом сервере видны изменения")

-- Брошенная метка (сервер упал) забирается сразу
local C = server("C")
local _, _, sd = C:load("p_2")
clock += C.lockStale + 1
start = clock
local s5 = A:load("p_2")
check(s5 == "ok" and clock == start, "брошенная метка забирается без ожидания")
check(C:save("p_2", sd, {}, false) == "lost", "упавший сервер не перезапишет")

-- Сбои хранилища: повтор, а если не помогло — ошибка, а не пустой профиль
mem.failNext = 2
local s6 = B:load("p_3")
check(s6 == "ok", "два сбоя подряд переживаем повтором")
mem.failNext = 100
local s7 = B:load("p_4")
check(s7 == "error", "хранилище лежит: загрузка не удалась, пустой профиль не пишется")
check(mem.data.p_4 == nil, "ничего не записано")
mem.failNext = 0

-- Версия строкой (ручная правка хранилища) не роняет загрузку, более новая не понижается (отчёт dot 232)
for _, c in ipairs({ { tostring(Schema.VERSION), Schema.VERSION }, { tostring(Schema.VERSION + 1), Schema.VERSION + 1 }, { "мусор", Schema.VERSION } }) do
	local p = Schema.defaults()
	p.version = c[1]
	p.currencies.seals = 70
	local ok, out = pcall(Schema.migrate, p)
	check(ok and out.version == c[2] and out.currencies.seals == 70, "версия строкой: " .. c[1] .. " " .. tostring(ok and out.version or out))
end

if failed == 0 then
	print("сохранение прогресса работает")
else
	print("ошибок: " .. failed)
	os.exit(1)
end
