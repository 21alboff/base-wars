-- Проверка группового боя на Арене без Studio: luau tests/arena.luau
-- Размеры построек проверяет tests/preview/render.py trials: там есть Vector3 и CFrame.
local Rules = require("../src/shared/ArenaRules")
local Trials = require("../src/shared/TrialRules")
local Schema = require("../src/shared/ProfileSchema")

local failed = 0
local function check(ok, text)
	if not ok then
		failed += 1
		print("ОШИБКА: " .. text)
	end
end

local function fighter(weapon, power2)
	local t = Schema.defaults().trials
	t.weapon, t.power2 = weapon, power2 or false
	return t
end

-- Сила группы: по самому слабому, сильный бой не ускоряет
for hall = 1, #Trials.Levels do
	local weak, strong = fighter(Trials.hallWeapon(hall)), fighter(10, true)
	local alone = Rules.groupPower({ weak }, hall)
	local both, who = Rules.groupPower({ strong, weak }, hall)
	check(both <= alone + 1e-9, "зал " .. hall .. ": с сильным другом удар не сильнее своего")
	check(Trials.hallWeapon(hall) == 10 or who == 2, "зал " .. hall .. ": слабый найден")
	-- время боя: здоровье растёт медленнее группы, на каждого приходится чуть меньше ударов
	for n = 1, Rules.MAX do
		local s = Rules.bossScale(n)
		check(math.abs(s.hp - ({ 1, 1.6, 2.2, 2.8 })[n]) < 1e-9, "здоровье босса против " .. n)
		check(s.hp / (n * both) >= 0.7 / alone - 1e-9, "вчетвером бой короче, чем одному, не больше чем на треть")
		check(s.damage >= 1 and s.damage <= 1.35 and s.tempo <= 1 and s.tempo >= 0.7, "урон и темп растут, но немного")
	end
end
check(Rules.bossScale(9).hp == Rules.bossScale(Rules.MAX).hp, "больше четырёх не считаем")
check(Rules.power(fighter(3), 5) < Rules.power(fighter(5), 5), "оружие ниже уровня арки слабее")

-- Босс выше уровнем бьёт больнее, чем больше разница, тем сильнее (просьба ilias 27.12)
for hall = 1, #Trials.Levels do
	local own = Trials.hallWeapon(hall)
	local plain = 16 * (Trials.Levels[hall].might or 1) -- удар с поправкой арки
	check(Rules.blow(16, own, hall, 120) == plain and Rules.blow(16, 10, hall, 120) == plain and Rules.hurtText(own, hall) == nil, "арка " .. hall .. ": своим уровнем урон без прибавки")
	for weapon = 2, own do
		check(Rules.hurt(weapon - 1, hall) >= Rules.hurt(weapon, hall) * 1.49, "арка " .. hall .. ": ниже уровень, больнее удар")
	end
	check(Rules.blow(30, 1, hall, 120) <= 90, "целый герой от одного удара не падает")
end
local steve = 16 * Trials.Levels[6].might
check(math.abs(Rules.blow(16, 4, 6, 120) - steve * 2.25) < 1e-6 and Rules.blow(100, 1, 13, 120) == 100 * Trials.Levels[13].might, "Стив против 4 уровня бьёт в 2,25 раза больнее")
check(string.find(Rules.hurtText(4, 6), "2,3 раза", 1, true) or string.find(Rules.hurtText(4, 6), "2,2 раза", 1, true), "предупреждение")

-- Награда: стоявший в стороне её не получает
check(Rules.earned(0, 100, 1), "одному — всегда")
check(not Rules.earned(5, 100, 4) and Rules.earned(7, 100, 4), "порог — четверть своей доли")

-- Платформа
local function nobody()
	return false
end
local pad = Rules.newPad()
local changed, refused = Rules.sync(pad, { "Аня" }, nobody, 0)
check(changed and Rules.leader(pad) == "Аня" and pad.autoAt == nil and pad.startAt == nil, "первый — старший, один ждёт сколько хочет")
check(not Rules.sync(pad, { "Аня" }, nobody, 500) and Rules.depart(pad, 500) == nil, "без старта никуда не едет")
check(not Rules.set(pad, "Боря", 2, true, nobody, 1), "чужой настройки не меняет")
check(not Rules.start(pad, "Боря", 1), "чужой не начинает")

-- только друзья
check(Rules.set(pad, "Аня", 3, true, nobody, 1) and pad.size == 3 and pad.friends, "старший выбрал троих и друзей")
changed, refused = Rules.sync(pad, { "Аня", "Боря" }, nobody, 2)
check(not changed and refused["Боря"] == "friends", "не друга не пускают")
local function all()
	return true
end
changed, refused = Rules.sync(pad, { "Аня", "Боря" }, all, 2)
check(changed and #pad.members == 2 and pad.autoAt == 2 + Rules.WAIT, "друг вошёл, пошёл срок")
Rules.set(pad, "Аня", nil, true, nobody, 3)
check(#pad.members == 1, "не друг вышел из группы сразу")
Rules.set(pad, "Аня", nil, false, nobody, 3)
check(pad.friends == false and pad.size == 3, "настройки меняются по одной")
for _, bad in ipairs({ 0, 5, 2.5, 0 / 0, math.huge, "3" }) do
	Rules.set(pad, "Аня", bad, nil, nobody, 3)
	check(pad.size == 3, "плохой размер отклонён")
end

-- набралось сколько выбрано: отсчёт сам, лишнего не берут
changed, refused = Rules.sync(pad, { "Аня", "Боря", "Вера", "Гена" }, nobody, 10)
check(pad.startAt == 10 + Rules.COUNTDOWN and #pad.members == 3 and refused["Гена"] ~= nil, "трое собрались, четвёртый ждёт")
check(not Rules.set(pad, "Аня", 4, nil, nobody, 11), "во время отсчёта настройки закрыты")
check(Rules.cancel(pad, "Аня", 11) and pad.startAt == nil, "отмена")
Rules.sync(pad, { "Аня", "Боря", "Вера" }, nobody, 11.1)
check(pad.startAt == nil, "после отмены полная группа сама не едет")
check(Rules.start(pad, "Аня", 12) and Rules.depart(pad, 14) == nil, "ещё не время")
local group = Rules.depart(pad, 15)
check(group and #group == 3 and #pad.members == 0 and pad.size == Rules.MAX, "уехали, платформа свободна")

-- старший ушёл: следующий становится старшим; все ушли — настройки сброшены
Rules.sync(pad, { "Аня", "Боря" }, nobody, 20)
Rules.sync(pad, { "Боря" }, nobody, 21)
check(Rules.leader(pad) == "Боря" and pad.autoAt == nil, "старшинство перешло")
Rules.set(pad, "Боря", 2, true, nobody, 21)
Rules.start(pad, "Боря", 21)
Rules.sync(pad, {}, nobody, 22)
check(#pad.members == 0 and pad.startAt == nil and not pad.friends and pad.size == Rules.MAX, "пустая платформа сброшена")

-- «только друзья», старший ушёл: у нового старшего свои друзья
do
	local own = Rules.newPad()
	local ofAnya = function(a, b)
		return a == "Аня" or b == "Аня"
	end
	Rules.sync(own, { "Аня" }, ofAnya, 0)
	Rules.set(own, "Аня", 4, true, ofAnya, 0)
	Rules.sync(own, { "Аня", "Боря", "Гена" }, ofAnya, 1)
	check(#own.members == 3, "друзья старшего на платформе")
	local _, no = Rules.sync(own, { "Боря", "Гена" }, ofAnya, 2)
	check(#own.members == 1 and no["Гена"] == "friends", "новый старший: не его друг вышел")
end

-- старший отошёл от экрана: остальные ждут не дольше WAIT
Rules.sync(pad, { "Аня", "Боря" }, nobody, 100)
Rules.sync(pad, { "Аня", "Боря" }, nobody, 100 + Rules.WAIT - Rules.COUNTDOWN)
check(pad.startAt == 100 + Rules.WAIT and #(Rules.depart(pad, 100 + Rules.WAIT) or {}) == 2, "поехали сами")

-- к кому ведёт подсказка
do
	local last = #Trials.Levels
	local function to(reached, skip, weapon)
		local best = {}
		for i = 1, last do
			best[i] = i <= reached and not skip[i] and 30 or false
		end
		return Rules.goal({ weapon = weapon or 10, reached = reached, best = best })
	end
	check(to(last, {}) == nil, "всё пройдено: цели нет")
	local new = to(last, { [7] = true, [8] = true })
	check(new ~= nil and new.hall == 7 and new.kind == "pad", "король побеждён, новые боссы нет: ведём к ближайшему")
	check(to(last, { [8] = true }, 1).kind == "dummy", "к новому боссу со слабым оружием: сначала манекен")
	check(to(last, { [last] = true, [7] = true }).hall == last, "последний открытый ещё не пройден: ведём к нему")
	check(Rules.goal({ outdated = true, weapon = 1, reached = 1, best = {} }).kind == "outdated", "профиль новее сервера: зовём перезайти")
	check(to(1, { true }).hall == 1, "новичок: первая арка")
	Trials.Levels[7].soon = true
	check(to(last, { [7] = true }) == nil, "к ещё не готовому боссу не зовём")
	Trials.Levels[7].soon = nil
end

if failed == 0 then
	print("Арена: все проверки группы пройдены")
else
	print("Арена: ошибок " .. failed)
	error("есть ошибки")
end
