-- Статистика игрока без Studio: luau tests/stats.luau
local Schema = require("../src/shared/ProfileSchema")
local MatchRewards = require("../src/shared/MatchRewards")
local PlayerStats = require("../src/shared/PlayerStats")

local failed = 0
local function check(ok, text)
	if not ok then
		failed += 1
		print("ОШИБКА: " .. text)
	end
end

local DAY = 86400
local function fresh()
	return Schema.migrate(nil)
end

-- Как сервер: награды и статистика одним разом, статистика только если матч ещё не записан
local function finish(d, result, key, info)
	return PlayerStats.finishMatch(d, result, (info.mode == "duel" or info.mode == "team") and "pvp" or "bot", 4 * DAY, key, info.race, false, info, MatchRewards)
end

-- Режим по тому, как прошёл матч
do
	check(PlayerStats.modeOf("bot", 1, "normal") == "bot", "1 против бота")
	check(PlayerStats.modeOf("bot", 2, "hard") == "teambot", "2 против ботов")
	check(PlayerStats.modeOf("pvp", 1) == "duel", "1 на 1")
	check(PlayerStats.modeOf("pvp", 2) == "team", "2 на 2")
	check(PlayerStats.modeOf("bot", 1, "tutorial") == "tutorial", "учебный матч")
end

-- Новый профиль: всё по нулям, строки режимов на месте
do
	local d = fresh()
	local v = PlayerStats.view(d)
	check(v.matches == 0 and v.winRate == nil, "пустой профиль без процента побед")
	check(#v.modes == 4, "четыре режима, учебный скрыт, пока не сыгран")
	check(#v.bots == 3, "три сложности бота")
	check(v.favoriteRace == nil and v.favoriteClass == nil, "любимых пока нет")
	check(v.best.fastestWin == 0, "побед ещё не было")
end

-- Старый профиль без новых полей получает их при загрузке, старые счётчики целы
do
	local old = { version = 1, stats = { matches = 7, wins = 4, losses = 3, draws = 0 } }
	local d = Schema.migrate(old)
	check(d.stats.matches == 7 and d.stats.wins == 4, "старые счётчики сохранились")
	check(type(d.stats.byMode.duel) == "table" and d.stats.byMode.duel.matches == 0, "строки режимов добавлены")
	check(type(d.stats.best) == "table" and d.stats.best.armyLevel == 0, "рекорды добавлены")
	local v = PlayerStats.view(d)
	check(v.matches == 7 and v.winRate == 57, "процент побед по старым матчам")
end

-- Матчи по режимам и сложности бота, любимые раса и класс, итоги и рекорды
do
	local d = fresh()
	local a = finish(d, "win", "s:1", { mode = "bot", difficulty = "easy", race = "Kingdom", class = "mage",
		gold = 820.7, camps = 5, towers = 2, armyLevel = 4, seconds = 900 })
	check(a and a.match and a.match.gold == 820 and a.match.camps == 5, "цифры матча на карточке")
	check(next(a.match.records) == nil, "первый матч рекордом не считается")
	local b = finish(d, "lose", "s:2", { mode = "duel", race = "Kingdom", class = "rogue",
		gold = 1200, camps = 7, towers = 1, armyLevel = 3, seconds = 1500 })
	check(b.match.records.gold and b.match.records.camps and not b.match.records.armyLevel, "рекорды золота и лагерей побиты, армии нет")
	local c = finish(d, "win", "s:3", { mode = "teambot", difficulty = "hard", race = "Pirates", class = "mage",
		gold = 300, camps = 2, towers = 4, armyLevel = 6, seconds = 600 })
	check(c.match.records.fastestWin and c.match.records.armyLevel, "быстрая победа и уровень армии")
	local dr = finish(d, "draw", "s:4", { mode = "team", race = "Kingdom", class = "necro",
		gold = 0, camps = 0, towers = 0, armyLevel = 2, seconds = 2400 })
	check(dr.match.result == "draw", "ничья")

	local s = d.stats
	check(s.byMode.bot.wins == 1 and s.byMode.duel.losses == 1 and s.byMode.teambot.wins == 1 and s.byMode.team.draws == 1, "по режимам")
	check(s.byBot.easy.wins == 1 and s.byBot.hard.wins == 1 and s.byBot.normal.matches == 0, "по сложности бота (и 2 против ботов тоже)")
	check(s.gold == 2320 and s.camps == 14 and s.towers == 7, "итоги золота, лагерей и башен")
	check(s.best.fastestWin == 600 and s.best.armyLevel == 6 and s.best.gold == 1200, "лучшее за матч")
	local v = PlayerStats.view(d)
	check(v.favoriteRace == "Kingdom" and v.favoriteRaceMatches == 3, "любимая раса")
	check(v.favoriteClass == "mage", "любимый класс")
	check(v.matches == 4 and v.wins == 2 and v.winRate == 50, "всего матчей и побед")

	-- тот же матч второй раз ничего не добавляет
	local again = finish(d, "win", "s:3", { mode = "teambot", difficulty = "hard", gold = 999, camps = 9 })
	check(again == nil and d.stats.gold == 2320 and d.stats.byMode.teambot.matches == 1, "повтор матча не считается")
end

-- Поражение не ставит рекорд быстрой победы; учебный матч не идёт в рекорды
do
	local d = fresh()
	finish(d, "lose", "s:1", { mode = "bot", difficulty = "normal", seconds = 100, armyLevel = 2, gold = 50 })
	check(d.stats.best.fastestWin == 0, "поражение — не победа")
	finish(d, "win", "s:2", { mode = "tutorial", difficulty = "tutorial", seconds = 120, armyLevel = 9, gold = 5000 })
	check(d.stats.best.fastestWin == 0 and d.stats.best.armyLevel == 2, "учебный матч не в рекордах")
	check(d.stats.byMode.tutorial.wins == 1 and d.stats.byBot.normal.matches == 1, "учебный в своей строке, не в сложности бота")
	check(#PlayerStats.view(d).modes == 5, "сыгранный учебный виден в окне")
	check(PlayerStats.realWins(d) == 0, "победа в учебном — ещё не победа")
	finish(d, "win", "s:3", { mode = "teambot", difficulty = "easy", seconds = 100, armyLevel = 2, gold = 50 })
	check(PlayerStats.realWins(d) == 1 and PlayerStats.realWins(nil) == 0 and PlayerStats.realWins({ stats = {} }) == 0, "победы вне урока")
end

-- После двух поражений подряд от Среднего снова Лёгкий, до трёх побед над ним
do
	local bot = { easyUntilWins = 3, easyAfterLosses = 2 }
	local d, n = fresh(), 0
	local function play(result, mode, difficulty)
		n += 1
		finish(d, result, "e:" .. n, { mode = mode, difficulty = difficulty, seconds = 100, armyLevel = 2, gold = 50 })
		return PlayerStats.wantsEasy(d, bot)
	end
	check(PlayerStats.wantsEasy(d, bot) and PlayerStats.wantsEasy(nil, bot), "новичку Лёгкий")
	play("win", "bot", "easy")
	check(play("win", "bot", "easy"), "две победы: ещё Лёгкий")
	check(not play("win", "bot", "easy"), "три победы: Средний")
	check(not play("lose", "bot", "normal"), "одно поражение от Среднего ещё ничего не меняет")
	check(not play("lose", "bot", "hard") and not play("lose", "duel"), "другие поражения не считаются")
	check(play("lose", "teambot", "normal"), "второе поражение от Среднего: снова Лёгкий")
	check(play("lose", "bot", "easy") and play("win", "tutorial", "tutorial"), "до победы вне урока так и остаётся")
	check(play("win", "bot", "easy") and play("win", "bot", "easy"), "двух побед над Лёгким мало")
	check(play("lose", "bot", "easy") and play("draw", "bot", "easy") and play("lose", "bot", "normal"), "между победами ничего не меняется")
	check(not play("win", "teambot", "easy"), "третья победа над Лёгким: снова Средний")
	check(d.stats.normalLosses == 0 and d.stats.easyWins == 0, "счёт начат заново")
	for _, strong in ipairs({ { "bot", "normal" }, { "bot", "hard" }, { "duel" }, { "team" } }) do
		play("lose", "bot", "normal")
		check(play("lose", "bot", "normal") and play("win", "bot", "easy"), "снова нужны три победы")
		check(not play("win", strong[1], strong[2]), "победа посильнее сразу возвращает Среднего: " .. strong[1])
	end
	play("lose", "bot", "normal")
	play("win", "bot", "easy")
	check(not play("lose", "bot", "normal"), "после одного поражения хватает одной победы над Лёгким")
	play("win", "bot", "normal")
	play("lose", "bot", "normal")
	play("win", "bot", "normal")
	check(not play("lose", "bot", "normal"), "победа между поражениями обрывает счёт")
end

-- Плохие данные: отрицательные, нечисла, огромные, чужие ключи
do
	local d = fresh()
	local r = PlayerStats.record(d, "win", { mode = "zzz", difficulty = "god", race = "../x", class = string.rep("a", 100),
		gold = -5, camps = 0 / 0, towers = 1e9, armyLevel = "7", seconds = math.huge })
	check(r.gold == 0 and r.camps == 0 and r.towers == PlayerStats.LIMITS.towers and r.armyLevel == 0, "числа очищены")
	check(r.seconds == PlayerStats.LIMITS.seconds, "длина матча с потолком")
	check(next(d.stats.races) == nil and next(d.stats.classes) == nil, "плохие ключи не записаны")
	check(PlayerStats.record(d, "left", {}) == nil, "вышедший не пишется в статистику")
	check(PlayerStats.record(d, "win", nil) ~= nil, "без цифр матча тоже не падает")
	for i = 1, 50 do
		PlayerStats.record(d, "win", { race = "r" .. i })
	end
	local n = 0
	for _ in pairs(d.stats.races) do
		n += 1
	end
	check(n == PlayerStats.MAX_KEYS, "рас в профиле не больше предела")
end

-- Ключ матча: до наград не отмечен, после — отмечен
do
	local d = fresh()
	check(not MatchRewards.isSeen(d, "s:9"), "новый матч не отмечен")
	finish(d, "win", "s:9", { mode = "bot", difficulty = "easy" })
	check(MatchRewards.isSeen(d, "s:9") and not MatchRewards.isSeen(d, ""), "записанный матч отмечен")
end

-- Сбой статистики (отчёт dot 81): печати выданы, цифры не испорчены наполовину и дописываются при следующем итоге
do
	local d = Schema.migrate(nil)
	local real = PlayerStats.record
	PlayerStats.record = function(data, result, info)
		data.stats.gold += 999 -- успело испортить часть цифр
		error("сбой")
	end
	local out = finish(d, "win", "f:1", { mode = "bot", difficulty = "easy", gold = 50 })
	check(out ~= nil and out.seals > 0 and out.match == nil, "при сбое статистики награды выданы")
	check(d.stats.gold == 0, "наполовину записанная статистика не попала в профиль")
	check(#d.rewards.statsRetry == 1, "матч в очереди повтора статистики")
	check(finish(d, "win", "f:1", { mode = "bot" }) == nil, "повтор того же матча не даёт наград второй раз")
	PlayerStats.record = real
	finish(d, "lose", "f:2", { mode = "bot", difficulty = "easy", gold = 20 })
	check(d.stats.gold == 70 and #d.rewards.statsRetry == 0, "после починки статистика первого матча дописана: " .. tostring(d.stats.gold))
	check(d.stats.matches == 2, "матчи в счётчике не задвоены")
end

-- Отложенный итог досчитывается при входе, без нового матча (отчёт dot 112)
do
	local d = fresh()
	local realGrant = MatchRewards.grantMatch
	MatchRewards.grantMatch = function()
		error("сбой наград")
	end
	finish(d, "win", "L", { mode = "bot", gold = 30 })
	check(PlayerStats.flushPending(d, MatchRewards) == 0 and #d.rewards.deferred == 1 and d.currencies.seals == 0,
		"сбой не прошёл: итог остаётся в очереди")
	MatchRewards.grantMatch = realGrant
	check(PlayerStats.flushPending(d, MatchRewards) == 1, "при входе итог досчитан")
	check(d.currencies.seals == MatchRewards.SEALS.win + MatchRewards.FIRST_OF_DAY and d.stats.gold == 30 and d.stats.matches == 1,
		"печати и статистика на месте: " .. tostring(d.currencies.seals))
	check(PlayerStats.flushPending(d, MatchRewards) == 0 and d.stats.matches == 1, "второй вход ничего не добавляет")
	check(finish(d, "win", "L", { mode = "bot", gold = 30 }) == nil, "тот же матч второй раз не засчитан")
end

-- Отложенный итог прошлого дня не откатывает счётчики текущего (отчёт dot 105)
do
	local d = Schema.migrate(nil)
	local realGrant = MatchRewards.grantMatch
	local breakA = true
	MatchRewards.grantMatch = function(data, result, mode, now, key, ...)
		if key == "A" and breakA then
			error("сбой наград")
		end
		return realGrant(data, result, mode, now, key, ...)
	end
	local function at(day, key)
		return PlayerStats.finishMatch(d, "win", "bot", day * DAY + 3600, key, nil, false, { mode = "bot" }, MatchRewards)
	end
	check(at(4, "A").deferred == true, "матч A прошлого дня отложен")
	local x = at(5, "X")
	check(x ~= nil and not x.deferred, "матч X посчитан")
	local week0 = d.rewards.weekMatches
	breakA = false
	local y = at(5, "Y")
	MatchRewards.grantMatch = realGrant
	check(#d.rewards.deferred == 0 and MatchRewards.isSeen(d, "A"), "A восстановлен")
	check(d.rewards.day == 5 and d.rewards.firstMatchToday == true, "день не откатился назад")
	check(d.rewards.weekMatches == week0 + 2, "неделя считает и A, и Y: " .. tostring(d.rewards.weekMatches))
	check(y ~= nil and y.seals == MatchRewards.SEALS.win + MatchRewards.WEEK_BONUS["3"], "второй матч дня без бонуса «первый за день»: " .. tostring(y and y.seals))
end

-- Сбой в расчёте наград после успешной статистики (отчёт dot 87): профиль не меняется, повтор считает один раз
-- Временный сбой не выдаётся за «уже записано» (отчёт dot 94): итог ждёт в очереди и считается со следующим матчем
do
	local d = Schema.migrate(nil)
	local realGrant = MatchRewards.grantMatch
	MatchRewards.grantMatch = function()
		error("сбой наград")
	end
	local failed = finish(d, "win", "g:1", { mode = "bot", difficulty = "easy", gold = 40 })
	check(failed ~= nil and failed.deferred == true, "при сбое наград итог отложен, а не «уже записан»")
	check(d.stats.gold == 0 and d.stats.matches == 0 and d.currencies.seals == 0 and not MatchRewards.isSeen(d, "g:1"),
		"профиль не изменён, кроме очереди")
	check(#d.rewards.deferred == 1, "итог в очереди отложенных")
	finish(d, "win", "g:1", { mode = "bot", gold = 40 })
	check(#d.rewards.deferred == 1, "повтор того же итога при сбое не задваивает очередь")
	MatchRewards.grantMatch = realGrant
	local out = finish(d, "lose", "g:2", { mode = "bot", difficulty = "easy", gold = 10 })
	check(out ~= nil and not out.deferred and out.seals > 0, "следующий матч посчитан")
	check(d.stats.gold == 50 and d.stats.matches == 2 and #d.rewards.deferred == 0 and MatchRewards.isSeen(d, "g:1"),
		"пропущенный матч восстановлен: " .. tostring(d.stats.gold) .. "/" .. tostring(d.stats.matches))
	check(finish(d, "win", "g:1", { mode = "bot", gold = 40 }) == nil and d.stats.gold == 50, "третий раз — ничего")
	-- переполнение очереди: старые выпадают, профиль цел
	MatchRewards.grantMatch = function()
		error("сбой наград")
	end
	for i = 1, 12 do
		finish(d, "win", "o:" .. i, { mode = "bot" })
	end
	check(#d.rewards.deferred == PlayerStats.DEFER_MAX, "очередь отложенных ограничена")
	MatchRewards.grantMatch = realGrant
end

-- Подписи
do
	check(PlayerStats.clock(905) == "15:05" and PlayerStats.clock(3725) == "1:02:05", "время матча")
	check(PlayerStats.number(12400) == "12 400" and PlayerStats.number(999) == "999" and PlayerStats.number(1000000) == "1 000 000", "числа с пробелами")
end

if failed > 0 then
	print(("stats: ошибок %d"):format(failed))
	error("stats")
end
print("статистика игрока в порядке")
