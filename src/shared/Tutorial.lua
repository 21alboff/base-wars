-- ModuleScript "Tutorial" -> ReplicatedStorage.Shared
-- Обучение новичка в режиме «Главнокомандующий»: тексты шагов и выбор, какой шаг показать.
-- Чистые функции без Roblox API, их проверяет tests/tutorial.luau. Показ — Client/TutorialUI.
--
-- Обучение идёт в первом матче против лёгкого бота и не останавливает игру. Шаги короткие, по одному действию.
-- Основные шаги идут по порядку: лес → удар → способность → казна. Шаги-события всплывают, когда
-- в матче случилось то, чему пора научить: открылся выбор бойца, враг у башни, есть куски реликвии,
-- открылась вторая способность, началась передышка. Шаг засчитывается, когда игрок сделал действие,
-- даже если карточка в этот момент не была на экране.
-- Каждый текст в двух видах: pc — клавиши и мышь, touch — кнопки на экране телефона.
-- Где кнопки другие, есть и pad — геймпад (привязки те же, что в HeroCombat и SkillsUI).

local M = {}

-- Казна сразу после первого лагеря: армия растёт только от сданного золота (живой тест: игрок бегал
-- по лагерям, ни разу не сдал золото и к 4 ходу проиграл с армией 1 уровня)
-- «Ещё лагерь»: волки дают 12, кабаны 16, а первый уровень армии стоит 30 — одного взноса не хватает,
-- урок ведёт к следующему лагерю, пока казна не наберёт на выбор бойца (отчёт dot 35).
M.CORE = { "intro", "move", "fight", "deposit", "skill", "grow" }
-- Шаги-события по важности: выбор бойца ограничен 15 секундами, поэтому он первый
M.EVENTS = { "choice", "defense", "pause", "skillF", "shop" }
M.URGENT = { choice = true } -- эти события показываются, даже когда ждёт сдача золота
-- Обучение пройдено, когда сделаны все основные шаги и хотя бы раз выбран боец
M.REQUIRED = { "intro", "move", "fight", "deposit", "skill", "grow", "choice" }

M.HELP = { cannon = "помогайте армии с пушки", tower = "защищайте свою башню" }
M.FIRST = { "Сначала бейте вожака", "Кабан целится — шаг вбок" } -- {first} шага «Бейте зверей»: волки, кабаны (вожака у них нет)
M.FINISH_TIME = 9 -- столько секунд висит карточка «Готово»
M.EVENT_TIMEOUT = 30 -- подсказка-событие (кроме выбора бойца) сама уходит, если игрок не сделал действие

-- Золото сдаётся само, как только герой вернулся на свою базу (решение ilias 27.12.2026): кнопки «В казну» нет.
-- target: на что указывает стрелка. Мир: "camp1" — свой лагерь 1 уровня, "treasury", "cannon".
-- Экран телефона: "attack", "shop", "skillQ", "skillW", "choice", "stick".
M.STEPS = {
	intro = {
		title = "Как победить",
		text = "Снесите Цитадель врага. Ваша армия сама идёт волнами по трём линиям. "
			.. "Сильнее она становится от золота, которое вы приносите на базу. Больше всего его дают звери в лесу.",
		touch = "Снесите Цитадель врага. Армия идёт сама, растёт от золота в казне.",
		button = "Понятно",
	},
	move = {
		title = "Бегите в лес",
		pc = "W A S D — идти. Зажмите Shift — бег. Бегите к лагерю с цифрой {camp}.",
		pad = "Левый стик — идти, нажмите на него — бег. Бегите к лагерю с цифрой {camp}.",
		touch = "Джойстик слева. Дотяните до края — бег. Бегите к лагерю {camp}.",
		target = "campEasy",
		touchTarget = "stick",
	},
	fight = {
		title = "Бейте зверей",
		pc = "Щёлкните мышью — удар, зажмите — серия: третий удар в ней сильнее. {first}.",
		pad = "R2 — удар, зажмите — серия: третий удар в ней сильнее. {first}.",
		touch = "Зажмите «Удар» — серия, третий удар сильнее. {first}.",
		target = "campEasy",
		touchTarget = "attack",
	},
	skill = {
		title = "Способность",
		pick = "Выберите способность в окне. Она останется с вами до конца матча.",
		pickTouch = "Выберите одну способность: она до конца боя.",
		pc = "Нажмите Q рядом с врагами — это ваша первая способность.",
		pad = "Нажмите L1 рядом с врагами — это ваша первая способность.",
		touch = "Нажмите обведённую кнопку слева от «Удара» — первая способность.",
		touchTarget = "skillQ",
	},
	deposit = {
		title = "Золото — в казну",
		text = "Армия растёт только от золота в казне, из кармана оно не работает. Вернитесь на свою базу: золото уйдёт в казну само.",
		touch = "Из кармана золото не работает. Вернитесь на базу: оно само уйдёт в казну.",
		target = "treasury",
	},
	grow = {
		title = "Ещё лагерь",
		text = "В казне {treasury} из {price} до нового уровня армии. Бейте лагерь с цифрой {camp} и снова несите золото на базу.",
		touch = "В казне {treasury} из {price}. Бейте лагерь {camp}, золото — на базу.",
		target = "campNext",
	},
	-- волки и кабаны побеждены, а рядом жив лагерь, который герою уже по силам (отчёт dot 367)
	strong = {
		title = "Лагерь по силам",
		text = "Ближние звери отдыхают. Вам по силам лагерь {camp}: {name}. Золото несите на базу.",
		touch = "Вам по силам лагерь {camp}: {name}. Золото — на базу.",
		target = "campStrong",
	},
	-- вместо «Ещё лагерь», пока волки и кабаны побеждены, а золота в кармане нет: идём к целой пушке.
	-- Без дела новичок стоял до двух минут подряд (отчёт dot 355). {help} — HELP: цела ли хоть одна пушка
	regrow = {
		title = "Звери вернутся",
		text = "Ближние звери отдыхают до следующего хода. Пока {help}.",
		target = "cannon",
	},
	-- вместо «Ещё лагерь», пока в кармане хватает на уровень: второй лагерь уже не нужен, пора на базу
	carry = {
		title = "Хватает на уровень",
		text = "Золота в кармане хватает на новый уровень армии. Вернитесь на свою базу: оно уйдёт в казну само.",
		touch = "Золота хватает на новый уровень армии. Вернитесь с ним на базу.",
		target = "treasury",
	},
	choice = {
		title = "Решение для армии",
		compact = true, -- карточку не показываем: окно выбора само крупное, под ним только подпись
		short = { pc = "Выберите решение мышью или клавишами 1, 2 и 3", pad = "Выберите решение", touch = "Нажмите на карточку решения" },
		pc = "Казна набрала на новый уровень армии. Выберите одно из трёх решений мышью или клавишами 1, 2 и 3. Красные полосы сверху показывают, что развивает враг.",
		pad = "Казна набрала на новый уровень армии. Выберите одно из трёх решений. Красные полосы сверху показывают, что развивает враг.",
		touch = "Новый уровень армии! Нажмите на карточку решения.",
		touchTarget = "choice",
		pcTarget = "choice",
	},
	defense = {
		title = "Защитите башню",
		pc = "Враги бьют вашу башню. У двери внешней башни нажмите E — пушка стреляет сама. Или зажмите E у башни, чтобы укрепить её.",
		pad = "Враги бьют вашу башню. Подойдите к двери внешней башни и поднимитесь к пушке, она стреляет сама. Или удерживайте кнопку «Укрепить башню».",
		touch = "Башню бьют! У её двери поднимитесь к пушке или держите «Укрепить башню».",
		target = "cannon",
	},
	-- вместо «Защитите башню», когда свободной целой пушки нет (внешние башни пали или за всеми сидят)
	fortify = {
		title = "Укрепите башню",
		pc = "Враги бьют вашу башню. Подойдите к ней и зажмите E, чтобы укрепить её.",
		pad = "Враги бьют вашу башню. Подойдите к ней и удерживайте кнопку «Укрепить башню».",
		touch = "Башню бьют! Подойдите к ней и держите «Укрепить башню».",
	},
	pause = {
		title = "Передышка",
		-- Предела ходов нет (Config.Army.turns = nil): матч идёт, пока не падёт Цитадель
		-- В передышку сервер сам переносит героя к алтарю (Heroes: GatesLocked), поэтому золото уходит без похода
		text = "Ход {turn} окончен, герой вернулся на базу, и золото само уходит в казну. Волн нет {pause} секунд. "
			.. "Если золота хватит на новый уровень армии, выберите решение.",
		touch = "Герой вернулся на базу, золото само уходит в казну. Волн нет {pause} с.",
		button = "Понятно",
	},
	-- вместо похода в лес и к пушкам, пока ворота замка закрыты (отчёт dot 398)
	rest = {
		title = "Ворота закрыты",
		text = "Идёт передышка, ворота откроются с началом хода. Пока загляните в магазин или посмотрите карту.",
		touch = "Они откроются с началом хода. Пока загляните в магазин.",
	},
	skillF = {
		title = "Вторая способность",
		pick = "Открылась вторая способность. Нажмите на сияющий круг уровня внизу, затем на светящуюся способность.",
		pickTouch = "Коснитесь сияющего круга уровня, затем светящейся способности.",
		pc = "Открылась вторая способность: клавиша F. На 5 уровне откроется третья, она работает сама.",
		pad = "Открылась вторая способность: кнопка R1. На 5 уровне откроется третья, она работает сама.",
		touch = "Вторая способность — обведённая кнопка слева выше «Удара».",
		touchTarget = "skillW",
	},
	shop = {
		-- покупают из любого места, купленное вдали лежит на базе (решение ilias 27.12.2026)
		title = "Магазин",
		pc = "Реликвий хватает на вещь. Откройте магазин под картой или клавишей B и купите её. Купленное вдали ждёт на базе.",
		pad = "Реликвий хватает на вещь. Откройте магазин под картой и купите её. Купленное вдали ждёт на базе.",
		touch = "Реликвий хватает: купите вещь в магазине. Она будет ждать на базе.",
		touchTarget = "shop",
		pcTarget = "shop",
	},
	finish = {
		-- учебный бой идёт до падения Цитадели, ещё 5–15 минут: без этих слов кажется, что урок завис (отчёт dot 163).
		-- Куда идти после боя, скажет лобби (NEXT)
		title = "Основы пройдены", -- не «закончены»: передышка, вторая способность и магазин ещё впереди (отчёт dot 419)
		text = "Теперь снесите Цитадель врага. Награда будет после конца боя. По ходу боя ещё подскажем. "
			.. "Красная цифра над лагерем — пока рано.",
		touch = "Снесите Цитадель. Награда — после конца боя. По ходу ещё подскажем.",
		button = "Доиграть",
	},
}

-- Напоминание про карман: в любом матче, и в обучении, и после него. {gold} — золото в кармане,
-- {level} — уровень армии, на который его хватает.
M.POCKET = {
	ready = {
		pc = "Хватает на {level} уровень армии! Вернитесь на базу: {gold} золота уйдёт в казну само",
		touch = "Хватает на {level} уровень армии! Несите {gold} золота на базу",
	},
	heavy = {
		pc = "В кармане {gold} золота, армии оно не помогает. Вернитесь на базу: оно само уйдёт в казну",
		touch = "В кармане {gold} золота, армии оно не помогает. Несите на базу",
	},
	-- советы первых боёв (M.tip), каждый один раз за матч
	forest = {
		pc = "Армия ждёт усиления. Победите зверей в лесу: за них дают золото",
		touch = "Армия ждёт усиления. Победите зверей в лесу",
	},
	small = {
		pc = "Отнесите золото на базу, даже если его мало: оно само уйдёт в казну",
		touch = "Отнесите золото на базу, даже если его мало",
	},
	more = { -- лагерь зачищен, а рядом есть ещё живой по силам: без зова ребёнок стоял почти минуту каждого хода (отчёт dot 447)
		pc = "Звери ещё есть: бегите к лагерю {camp}, {name}",
		touch = "Звери ещё есть: бегите к лагерю {camp}, {name}",
	},
	next = {
		pc = "Здесь звери отдыхают. Вам по силам лагерь {camp}: {name}",
		touch = "Здесь звери отдыхают. Вам по силам лагерь {camp}: {name}",
	},
	cannon = {
		pc = "Ближние звери отдыхают до следующего хода. Пока помогайте армии с пушки",
		touch = "Ближние звери отдыхают. Пока помогайте армии с пушки",
	},
	help = { -- в лес звали, а игрок не идёт: дело найдётся и на линии (отчёт dot 371)
		pc = "Помогите армии на линии: поднимитесь к пушке, она у двери вашей внешней башни",
		touch = "Помогите армии: поднимитесь к пушке у внешней башни",
	},
	horn = {
		pc = "Рог готов. Нажмите V, чтобы защитить все три линии",
		pad = "Рог готов. Нажмите крестовину вверх, чтобы защитить все три линии",
		touch = "Рог готов. Нажмите, чтобы защитить все три линии",
	},
}
M.POCKET_HEAVY = 30 -- с такого золота в кармане напоминаем, даже если на уровень ещё не хватает
M.POCKET_HEAVY_AFTER = 25 -- секунд без сдачи, прежде чем напомнить про полный карман

-- Какое напоминание показать: "ready" — карман + казна дают новый уровень армии, "heavy" — в кармане
-- много золота и его давно не сдавали, nil — ничего. idle — секунд с последней сдачи (или с появления золота).
function M.pocketNudge(pocket, treasury, nextPrice, idle)
	if not pocket or pocket <= 0 then
		return nil
	end
	if nextPrice and treasury and treasury < nextPrice and treasury + pocket >= nextPrice then
		return "ready"
	end
	if pocket >= M.POCKET_HEAVY and (idle or 0) >= M.POCKET_HEAVY_AFTER then
		return "heavy"
	end
	return nil
end

-- Советы первых боёв (отчёт dot 285: против живого соперника новичок не знал про лес, взнос и Рог).
-- Показываем, пока побед вне урока меньше, чем для Лёгкого бота (Config.Bot.easyUntilWins), но не дольше стольких боёв:
-- после урока и двух поражений ребёнок оставался без подсказок (отчёт dot 458)
M.TIP_MATCHES = 8 -- предел для тех, кто уже хоть раз победил
M.TIP_VETERAN = 15 -- с такого числа побед советы после поражений не возвращаются (отчёт dot 475)
M.TIP_TIME = 12 -- секунд на экране
M.TIP_WALK_TIME = 25 -- советы «к пушке» и «к лагерю по силам» висят дольше: туда надо добежать по стрелке
M.TIP_WALK_AFTER = 5 -- секунд без добычи, когда волки и кабаны побеждены или только что вернулись
M.TIP_FOREST_AFTER = 45 -- секунд без добычи при пустом кармане
M.TIP_MORE_AFTER = 4 -- секунд после добычи или сдачи до зова в следующий лагерь
M.TIP_MORE_HEALTH = 0.35 -- здоровья меньше — в новый бой не зовём
M.TIP_SMALL_AFTER = 20 -- секунд золото лежит в кармане, а игрок в этом матче ещё ничего не сдал

-- Новичок ли игрок. wins и matches — победы и законченные бои вне урока, nil — профиль не пришёл.
-- tooHard (PlayerStats.normalTooHard) — Средний побеждает раз за разом: советы возвращаются до трёх побед над Лёгким
-- или одной над кем посильнее, сколько бы боёв ни прошло (отчёты dot 473, 475)
-- newBot — идёт бой со Средним, а побед над ним ещё нет: там советы нужнее всего (отчёт dot 490)
function M.novice(wins, matches, untilWins, tooHard, newBot)
	if wins == nil or matches == nil then
		return false
	elseif (tooHard or newBot) and wins < M.TIP_VETERAN then
		return true
	end
	return wins < untilWins and (wins == 0 or matches < M.TIP_MATCHES)
end

-- Кому говорить, что Рог готов: он открывается поздно и часто впервые уже после советов новичка (отчёт dot 482)
function M.hornNews(wins)
	return wins ~= nil and wins < M.TIP_VETERAN
end

-- Какой совет пора начать: "horn", "more", "small", "forest", "next", "cannon", "help" или nil. shown[вид] = true — в этом матче уже был
-- ("forest" клиент разрешает снова, когда побеждённые звери вернулись с новым ходом, отчёт dot 389)
-- ("next", "cannon" и "help" — в этом ходу: звери отдыхают каждый ход, сбрасывает клиент).
-- snap: novice (M.novice), hornNews (M.hornNews), horn (Рог открыт и готов), pocket, gave (сдал за матч),
--   more (цифра ближайшего живого лагеря по силам; nil — нет, герой уже в лагере, за пушкой или ранен), moreIdle (секунд
--   после добычи или сдачи в этом ходу), inCamp (герой в живом лагере); shown.more клиент сбрасывает с новой добычей и сдачей,
--   pocketIdle (секунд золото лежит в кармане), lootIdle (секунд без добычи), camp (есть незачищенный лагерь рядом с базой),
--   next (цифра живого лагеря от 3 и выше, который герою по силам), cannon (есть целая пушка); за пушкой оба пусты,
--   refuse (секунд без добычи после совета про лес или после начала хода), back (секунд, как побеждённые звери вернулись
--   и ход начался; nil — не возвращались или добыча уже была), pause (передышка: ворота закрыты, никуда не зовём)
function M.tip(snap, shown)
	if snap.horn and not shown.horn and (snap.novice or snap.hornNews) then
		return "horn"
	end
	if not snap.novice then
		return nil
	end
	if snap.more and not snap.pause and (snap.moreIdle or 0) >= M.TIP_MORE_AFTER and not shown.more then
		return "more"
	end
	local pocket = snap.pocket or 0
	if pocket > 0 then
		-- от POCKET_HEAVY о том же говорит обычное напоминание; есть кого бить — сдача подождёт, пока зов туда не пропущен (отчёт dot 453)
		local small = (not snap.more or shown.more) and not snap.inCamp and pocket < M.POCKET_HEAVY and (snap.gave or 0) <= 0 and (snap.pocketIdle or 0) >= M.TIP_SMALL_AFTER
		return small and not shown.small and "small" or nil
	end
	if snap.pause then
		return nil
	end
	if not snap.camp then
		if (snap.lootIdle or 0) < M.TIP_WALK_AFTER then
			return nil
		elseif snap.next and not shown.next then
			return "next" -- не пошёл за время совета — следующим зовём к пушке (отчёт dot 360)
		end
		return snap.cannon and not shown.cannon and "cannon" or nil
	end
	if not shown.forest then
		return ((snap.lootIdle or 0) >= M.TIP_FOREST_AFTER or (snap.back or 0) >= M.TIP_WALK_AFTER) and "forest" or nil
	end
	return snap.cannon and (snap.refuse or 0) >= M.TIP_FOREST_AFTER and not shown.help and "help" or nil
end

-- Совет ещё нужен: игрок его пока не выполнил
function M.tipHolds(kind, snap)
	if kind == "horn" then
		return snap.horn == true
	elseif kind == "small" then
		return (snap.pocket or 0) > 0 and (snap.gave or 0) <= 0 and not snap.inCamp
	elseif kind == "more" then
		return snap.more ~= nil
	elseif kind == "help" then
		return (snap.pocket or 0) <= 0 and snap.cannon == true
	elseif kind == "next" then
		return (snap.pocket or 0) <= 0 and not snap.camp and snap.next ~= nil
	elseif kind == "cannon" then
		return (snap.pocket or 0) <= 0 and not snap.camp and snap.cannon == true
	end
	return (snap.pocket or 0) <= 0 and snap.camp == true
end

-- Советы, которые зовут за ворота замка: в передышке ворота закрыты, такой совет ждёт начала хода (отчёт dot 376)
M.TIP_WALK = { more = true, forest = true, next = true, cannon = true, help = true }

function M.pocketText(kind, touch, vars, pad)
	local s = M.POCKET[kind]
	if not s then
		return ""
	end
	local t = pad and s.pad or touch and s.touch or s.pc
	return (string.gsub(t, "{(%w+)}", function(k)
		return vars and vars[k] ~= nil and tostring(vars[k]) or "{" .. k .. "}"
	end))
end

-- После учебного матча в лобби: полоса и стрелка зовут в круг режима, в круге обводится выбор сложности.
-- Название в кавычках — то же, что на щите круга (Modes.get(NEXT_MODE).name), это сверяет тест
M.NEXT_MODE = "bot"
M.NEXT = {
	pc = "Дальше: встаньте в круг «1 против бота» и выберите сложность",
	touch = "Дальше: встаньте в круг «1 против бота», выберите сложность",
}
M.PORTAL_TIME = 60 -- столько секунд после слайдов первого входа стрелка ведёт к порталу «Учебный матч»
M.NEXT_TIME = 60 -- столько секунд после возвращения в лобби показываем следующий шаг

-- Что показать в лобби после урока: "go" — звать в круг, "pick" — обвести сложность, nil — ничего.
-- snap: zone (герой в круге и панель «Перед боем» открыта), difficulty (в ней видна сложность бота),
--   panel (открыта любая панель лобби), guest (в группе, но не лидер: режим выбирает лидер), away (замок, Арена)
function M.nextHint(snap)
	if snap.away or snap.guest then
		return nil
	elseif snap.zone and snap.difficulty then
		return "pick"
	elseif snap.panel and not snap.zone then
		return nil
	end
	return "go"
end

-- Подсказка над лагерем при первой встрече: по виду лагеря (Config.Creeps.camps[].kind)
M.CAMP_HINTS = {
	wolves = "Волк покраснел — отойдите! Первым бейте вожака", -- красное впервые видно здесь (отчёт dot 498)
	boars = "Кабан целится — шагните вбок. Фиолетовая лужа жжёт: выйдите",
	golem = "Красный круг — сейчас ударит. Огненные шары кружат: не стойте на их пути",
	golemBoars = "Голем бьёт по кругу, кабаны разбегаются. Из фиолетовой лужи сразу выбегайте",
	troll = "Стив лечится, если его не бить. Шары и лужи — обходите",
	trollDen = "Сначала вожак. Красное по всему лагерю — бегите в зелёный круг",
	shrine = "Святилище: шары, лужи и обвал. Перед обвалом ищите зелёный круг",
}

-- Сколько секунд ребёнок читает строку на экране (как у подсказок Арены): тире и цифры словами не считаем
function M.readTime(text)
	local words = 0
	for word in string.gmatch(text, "%S+") do
		if string.find(word, "[%a\128-\255]") and word ~= "—" then
			words += 1
		end
	end
	return 3 + 0.4 * words
end

-- Сколько секунд подсказка лагеря должна провисеть, чтобы считаться прочитанной: примерно полсекунды на слово,
-- ребёнок читает медленнее взрослого (отчёты dot 393, 404)
function M.campHintRead(kind)
	return utf8.len(M.CAMP_HINTS[kind]) * 0.09
end

local function isIn(list, id)
	for _, v in ipairs(list) do
		if v == id then
			return true
		end
	end
	return false
end

-- Какие шаги-события сейчас уместны. snap — снимок матча у клиента:
--   pocket (золото в кармане), paying (только что сдал, сервер ещё не ответил), carry (золота в кармане хватает на уровень армии), campsEmpty (волки и кабаны побеждены и ещё не вернулись),
--   strong (есть живой лагерь по силам), cannon (false — свободной целой пушки нет), choiceOpen, towerHurt, phase ("battle"/"pause"), level, shards, shopPrice (самая дешёвая вещь), skillWReady
function M.triggered(id, snap)
	if id == "choice" then
		return snap.choiceOpen == true
	elseif id == "defense" then
		return snap.towerHurt == true
	elseif id == "pause" then
		return snap.phase == "pause"
	elseif id == "skillF" then
		return (snap.level or 1) >= (snap.skillWLevel or 3)
	elseif id == "shop" then
		return (snap.shards or 0) >= (snap.shopPrice or 1)
	end
	return false
end

-- Какой шаг показать. done[id] = true — шаг сделан, dropped[id] = true — подсказку убрали по времени.
-- Возвращает id шага или nil, если показывать нечего.
function M.pick(snap, done, dropped)
	dropped = dropped or {}
	if not done.intro then
		return "intro"
	end
	-- Пока золото не сдано, подсказку про казну перебивает только выбор бойца: иначе лавка или вторая
	-- способность уводят новичка, и сдача теряется (живой тест)
	-- Лагерь засчитан, а доля золота вышла нулевой: сдавать нечего, сначала ещё лагерь (отчёт dot 357)
	local broke = snap.pocket == 0 and not snap.paying
	local holdDeposit = done.fight and not done.deposit and not broke
	for _, id in ipairs(M.EVENTS) do
		-- Лавка — после первого взноса и с пустым карманом: гоблин стоит у того же алтаря, а с золотом сначала казна.
		-- Осколки приходят раньше, чем сервер засчитает лагерь, поэтому holdDeposit тут мало (мелькала на 2 секунды)
		local early = id == "shop" and (not done.deposit or (snap.pocket or 0) > 0)
		local shut = id == "defense" and snap.phase == "pause" -- башня и пушка за воротами
		if not done[id] and not dropped[id] and not early and not shut and M.triggered(id, snap)
			and (not holdDeposit or M.URGENT[id]) then
			if id == "defense" and snap.cannon == false then
				return "fortify"
			end
			return id
		end
	end
	for _, id in ipairs(M.CORE) do
		if not done[id] then
			local hunt = id == "move" or id == "fight" or id == "grow" or id == "deposit" and broke
			if hunt and snap.carry then
				return "carry" -- золото могла дать и башня: полоса и стрелка вместе зовут к казне
			elseif hunt and snap.phase == "pause" and (snap.pocket or 0) <= 0 then
				return "rest"
			elseif hunt and snap.campsEmpty then
				return (snap.pocket or 0) > 0 and "deposit" or snap.strong and "strong" or "regrow"
			end
			return id == "deposit" and broke and "grow" or id
		end
	end
	return nil
end

-- Короткая подпись под обведённым окном (для шагов compact)
function M.caption(id, touch, pad)
	local s = M.STEPS[id]
	return s and s.short and (pad and s.short.pad or touch and s.short.touch or s.short.pc) or nil
end

-- Где цели стрелки «Сюда» на карте (X и Z). Клиент считает их сам: при подгрузке мира по частям
-- дальний лагерь или казна могут ещё не прийти на телефон, а стрелка нужна сразу.
-- Те же формулы, что у сервера: Server.Heroes (алтарь, казна, гоблин), Server.Heroes.Creeps (лагеря),
-- Server.LaneDefense (пушки).
-- Работает ли пушка линии: lane — доля прочности четырёх башен линии (state.myTowers).
-- Башни равной силы, внешняя пара — половина линии: больше половины значит, что хотя бы одна внешняя
-- башня, а с ней и её пушка, цела. Ровно половина и меньше — пушки, скорее всего, уже нет.
function M.cannonLaneAlive(fraction)
	return fraction ~= nil and fraction > 0.5 and fraction <= 1
end

-- Пушка: дверь внешней башни линии lane (slot — какая из двух башен), laneZ — BattleSim.laneZ.
function M.place(config, side, name, lane, laneZ, slot)
	local f = side == 1 and 1 or -1
	local altarX = -f * (config.Map.CitadelX - config.Hero.altarForward)
	local campLevel = tonumber(string.match(name, "^camp(%d)$"))
	if campLevel then
		for _, def in ipairs(config.Creeps.camps) do
			if def.level == campLevel then
				return -f * def.x, def.z
			end
		end
	elseif name == "treasury" then
		return altarX, config.Army.treasuryOffset
	elseif name == "cannon" and lane and laneZ then
		-- Пушка стоит на внешней башне, кнопка «Сесть за пушку» — у двери позади башни (Server.LaneDefense).
		-- Башен на линии две, по обе стороны дороги: slot 1 — со стороны меньшего Z, 2 — большего.
		local towerX = -f * config.Map.OuterTowerX
		local e = slot == 2 and 1 or -1
		return towerX - f * 7, laneZ(lane, towerX) + e * config.Map.TowerSide
	end
	return nil
end

function M.finished(done)
	for _, id in ipairs(M.REQUIRED) do
		if not done[id] then
			return false
		end
	end
	return true
end

function M.isEvent(id)
	return id == "fortify" or isIn(M.EVENTS, id)
end

-- Текст шага под устройство. touch = true — телефон или планшет.
-- vars подставляются в {скобки}; picked = false — способность ещё не выбрана, показать текст выбора;
-- pad = true — в руках геймпад.
function M.text(id, touch, vars, picked, pad)
	local s = M.STEPS[id]
	if not s then
		return ""
	end
	local t
	-- На телефоне короткий текст: карточка там 260 пикселей и не выше ~90
	if s.pick and picked == false then
		t = touch and s.pickTouch or s.pick
	elseif pad and s.pad then
		t = s.pad -- и на телефоне, если к нему подключён геймпад
	elseif touch then
		t = s.touch or s.text or ""
	else
		t = s.pc or s.text or ""
	end
	if vars then
		t = string.gsub(t, "{(%w+)}", function(k)
			local v = vars[k]
			return v ~= nil and tostring(v) or "{" .. k .. "}"
		end)
	end
	return t
end

-- На сколько градусов повернуть взгляд (dx, dz) к точке (tx, tz) от героя: знак — сторона, 0 — цель уже в кадре.
-- Портал стоит сбоку от входа, и стрелка над ним сама в кадр не попадает.
M.LOOK_FREE = 25 -- в этих градусах от середины экрана цель видна и на телефоне
function M.turnTo(dx, dz, tx, tz)
	if (dx == 0 and dz == 0) or (tx == 0 and tz == 0) then
		return 0
	end
	local a = math.deg(math.atan2(dx, dz) - math.atan2(tx, tz))
	a = (a + 180) % 360 - 180
	return math.abs(a) > M.LOOK_FREE and -a or 0
end

-- На что указывать: на телефоне сначала кнопка экрана, если она есть у шага
function M.target(id, touch)
	local s = M.STEPS[id]
	if not s then
		return nil, nil
	end
	local screen = touch and s.touchTarget or (not touch and s.pcTarget) or nil
	return s.target, screen
end

return M
