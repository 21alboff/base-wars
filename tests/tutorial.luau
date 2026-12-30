-- Обучение без Studio: luau tests/tutorial.luau
local Config = require("../src/shared/Config")
local T = require("../src/shared/Tutorial")

local failed = 0
local function check(ok, text)
	if not ok then
		failed += 1
		print("ОШИБКА: " .. text)
	end
end

-- У каждого шага есть заголовок и текст для компьютера и для телефона
local function allSteps()
	local list = {}
	for _, id in ipairs(T.CORE) do
		table.insert(list, id)
	end
	for _, id in ipairs(T.EVENTS) do
		table.insert(list, id)
	end
	table.insert(list, "finish")
	return list
end
for _, id in ipairs(allSteps()) do
	local s = T.STEPS[id]
	check(s ~= nil, "есть шаг " .. id)
	if s then
		check(type(s.title) == "string" and #s.title > 0, id .. ": заголовок")
		local pc, touch = T.text(id, false), T.text(id, true)
		check(#pc > 0 and #touch > 0, id .. ": текст для обоих устройств")
		-- Короткие шаги: на телефоне текст должен влезть в карточку в три-четыре строки
		check(utf8.len(pc) <= 190 and utf8.len(touch) <= 190, id .. ": текст не длиннее 190 знаков")
		-- Телефон: карточка узкая и низкая, текст короткий
		check(utf8.len(touch) <= 75, id .. ": текст для телефона не длиннее 75 знаков")
		if s.pick then
			check(utf8.len(T.text(id, true, nil, false)) <= 75, id .. ": выбор способности на телефоне коротко")
		end
		-- Телефонный текст не говорит про клавиатуру и мышь
		do
			for _, word in ipairs({ "Shift", "мыш", "клавиш", " G", " E", " Q", " F" }) do
				check(not string.find(touch, word, 1, true), id .. ": в тексте для телефона нет «" .. word .. "»")
			end
		end
	end
end

-- Клавиши в тексте совпадают с теми, что работают в игре
check(string.find(T.text("skill", false), Config.HeroClasses.keys.Q, 1, true) ~= nil, "клавиша первой способности")
check(string.find(T.text("skillF", false), Config.HeroClasses.keys.W, 1, true) ~= nil, "клавиша второй способности")

-- Первый уровень армии не набрать одним лагерем: поэтому в уроке есть шаг «Ещё лагерь»,
-- а двух ближних лагерей (1 и 2) вместе с ним должно быть близко к цене
local price = Config.Army.levels[2].price
check(Config.Creeps.levels[1].gold < price, "одного лагеря на уровень не хватает — нужен шаг «Ещё лагерь»")
local growText = T.text("grow", true, { treasury = 12, price = price, camp = 2 })
check(not string.find(growText, "{", 1, true), "в «Ещё лагерь» подставлены числа")

for _, first in ipairs(T.FIRST) do
	check(utf8.len(T.text("fight", true, { first = first })) <= 75, "«Бейте зверей» на телефоне коротко: " .. first)
end
for _, help in pairs(T.HELP) do
	check(utf8.len(T.text("regrow", true, { help = help })) <= 75, "«Звери вернутся» на телефоне коротко: " .. help)
end

-- Золото сдаётся само на базе: ни один текст не зовёт нажимать или держать кнопку казны, к сундуку подходить не нужно
do
	local function clean(where, s)
		for _, word in ipairs({ "зажмите G", "(G ", "зажмите Y", "(Y ", "«В казну»", "сундук", "сдайте", "Сдайте" }) do
			check(not string.find(s, word, 1, true), "казна без кнопки, " .. where .. ": " .. s)
		end
	end
	for _, list in ipairs({ T.STEPS, T.POCKET }) do
		for id, s in pairs(list) do
			for _, k in ipairs({ "text", "pc", "pad", "touch" }) do
				clean(id, s[k] or "")
			end
		end
	end
	for _, id in ipairs({ "deposit", "carry" }) do
		check(utf8.len(T.text(id, true)) <= 80 and string.find(T.text(id, true), "на базу", 1, true) ~= nil, "«" .. id .. "» на телефоне коротко")
	end
end

-- Подстановки в передышке
local pauseText = T.text("pause", false, { turn = 1, pause = Config.Army.pause })
check(not string.find(pauseText, "{", 1, true), "в передышке подставлены все числа")
check(string.find(pauseText, tostring(Config.Army.pause), 1, true) ~= nil, "передышка называет свои секунды")

-- Подсказка над каждым видом лагеря
for _, camp in ipairs(Config.Creeps.camps) do
	check(T.CAMP_HINTS[camp.kind] ~= nil, "подсказка над лагерем " .. camp.kind)
end

-- Способности открываются на тех уровнях, что обещает текст
check(Config.HeroClasses.unlock.Q == 1, "первая способность с 1 уровня")
check(string.find(T.text("skillF", false), tostring(Config.HeroClasses.unlock.E), 1, true) ~= nil, "уровень пассивной в тексте")

-- Цели стрелки: на своей половине карты
for side = 1, 2 do
	local own = side == 1 and -1 or 1 -- синие слева (X < 0), красные справа
	for _, name in ipairs({ "camp1", "camp2", "treasury" }) do
		local x, z = T.place(Config, side, name)
		check(x ~= nil and z ~= nil, "есть место цели " .. name)
		check(x ~= nil and x * own > 0, name .. " на своей половине, сторона " .. side)
	end
end

-- Пушка: дверь внешней башни, как в Server.LaneDefense (башня в BattleSim.buildBases, дверь на 7 стадов ближе к своему замку)
local Sim = require("../src/shared/BattleSim").new(Config)
for side = 1, 2 do
	local f = side == 1 and 1 or -1
	for lane = 1, 3 do
		for slot = 1, 2 do
			local x, z = T.place(Config, side, "cannon", lane, Sim.laneZ, slot)
			local tx = -f * Config.Map.OuterTowerX
			local tz = Sim.laneZ(lane, tx) + (slot == 2 and 1 or -1) * Config.Map.TowerSide
			check(x == tx - f * 7 and z == tz, string.format("дверь пушки стороны %d линии %d башни %d", side, lane, slot))
		end
	end
end

-- Пушка работает, пока стоит внешняя башня: правило «больше половины линии» верно, только если башни равны
check(Config.Buildings.Tower.hp == Config.Buildings.GateTower.hp, "внешние и привратные башни одной прочности")
check(T.cannonLaneAlive(1) and T.cannonLaneAlive(0.6), "линия цела — пушка работает")
check(not T.cannonLaneAlive(0.5) and not T.cannonLaneAlive(0.2) and not T.cannonLaneAlive(nil), "внешняя пара пала — пушки нет")

-- Поворот камеры к порталу: после поворота на этот угол (CFrame.Angles(0, a, 0)) взгляд смотрит на цель
for _, c in ipairs({ { 0, -1, 1, 0 }, { 0, -1, -0.9, 0.5 }, { 1, 0, -1, 0.1 }, { 0.3, 0.7, -0.6, -0.2 } }) do
	local a = math.rad(T.turnTo(c[1], c[2], c[3], c[4]))
	local x, z = c[1] * math.cos(a) + c[2] * math.sin(a), -c[1] * math.sin(a) + c[2] * math.cos(a)
	local len = math.sqrt(x * x + z * z) * math.sqrt(c[3] ^ 2 + c[4] ^ 2)
	check((x * c[3] + z * c[4]) / len > 0.999, "камера повернулась к порталу")
	check(math.abs(a) <= math.pi + 1e-6, "поворот по короткой стороне")
end
check(T.turnTo(0, -1, 0.2, -1) == 0, "портал уже в кадре — камеру не трогаем")

-- Геймпад: в текстах нет мыши и клавиш, подпись под выбором бойца тоже своя
for id in pairs(T.STEPS) do
	local t = T.text(id, false, nil, true, true) .. (T.caption(id, false, true) or "")
	for _, word in ipairs({ "мыш", "клавиш", "W A S D", "Shift", " E ", " G", "Щёлкните" }) do
		check(not string.find(t, word, 1, true), "геймпад, шаг " .. id .. ": " .. word)
	end
end
check(string.find(T.text("fight", true, nil, true, true), "R2", 1, true) ~= nil, "телефон с геймпадом: кнопки геймпада")
check(string.find(T.pocketText("horn", false, {}, true), "крестовину", 1, true) ~= nil, "полоса советов: кнопка геймпада")

-- Порядок шагов
local done, dropped = {}, {}
local snap = { phase = "battle", level = 1, shards = 0, skillWLevel = Config.HeroClasses.unlock.W }
check(T.pick(snap, done) == "intro", "сначала вступление")
done.intro = true
check(T.pick(snap, done) == "move", "потом бег к лагерю")
-- Выбор бойца перебивает основной шаг
snap.choiceOpen = true
check(T.pick(snap, done) == "choice", "выбор бойца важнее всего")
done.choice = true
snap.choiceOpen = false
check(T.pick(snap, done) == "move", "после выбора снова основной шаг")
-- Шаг засчитан в фоне: карточка переходит дальше
done.move, done.fight = true, true
check(T.pick(snap, done) == "deposit", "после первого лагеря сразу казна")
snap.shards = 1
check(T.pick(snap, done) == "deposit", "лавка не перебивает казну, пока золото не сдано")
snap.choiceOpen = true
check(T.pick(snap, { intro = true, move = true, fight = true }) == "choice", "выбор бойца перебивает и казну")
snap.choiceOpen, snap.shards = false, 0
done.deposit = true
check(T.pick(snap, done) == "skill", "потом способность")
done.skill = true
check(T.pick(snap, done) == "grow", "потом ещё лагерь, пока казна не наберёт на уровень")
snap.campsEmpty = true
check(T.pick(snap, done) == "regrow", "оба лагеря пусты — ждём следующего хода")
snap.carry = true
check(T.pick(snap, done) == "carry", "лагеря пусты, но золота хватает — в казну")
snap.campsEmpty, snap.carry = nil, nil
-- Отчёт dot 357: зверей победили без новичка, доля золота 0, золото дала башня
do
	local function at(d, t)
		local s = { phase = "battle", level = 1, shards = 0, pocket = 0 }
		for k, v in pairs(t) do
			s[k] = v
		end
		return T.pick(s, d)
	end
	local go, hit, paid = { intro = true }, { intro = true, move = true, fight = true }, { intro = true, move = true, fight = true, deposit = true, skill = true }
	check(at(go, { campsEmpty = true }) == "regrow", "лагеря пусты с самого начала — не на пустую поляну")
	check(at(go, { carry = true, pocket = 15 }) == "carry", "золота башни хватает — к казне")
	check(at(hit, {}) == "grow" and at(hit, { campsEmpty = true }) == "regrow", "лагерь засчитан без золота — не в казну")
	check(at(hit, { pocket = 5 }) == "deposit" and at(hit, { paying = true }) == "deposit", "есть что сдать — в казну")
	check(at(paid, { campsEmpty = true, strong = true }) == "strong", "ближние пусты, голем по силам — к нему")
	check(at(paid, { towerHurt = true, cannon = true }) == "defense" and at(paid, { towerHurt = true, cannon = false }) == "fortify",
		"свободной пушки нет — только укрепить башню")
	local hurt = { phase = "pause", towerHurt = true, cannon = true, campsEmpty = true, strong = true }
	local paused = { intro = true, move = true, fight = true, deposit = true, skill = true, pause = true }
	check(at(paused, hurt) == "rest" and at({ intro = true, pause = true }, { phase = "pause" }) == "rest", "передышка: за ворота не зовём")
	check(at(paused, { phase = "pause", pocket = 5, campsEmpty = true }) == "deposit", "передышка: золото на руках — в казну")
	check(T.target("rest", true) == nil and utf8.len(T.text("rest", true)) <= 75, "«Ворота закрыты»: без стрелки и коротко")
	check(T.isEvent("fortify"), "«Укрепите башню» уходит по времени, как «Защитите башню»")
	for level = 3, #Config.Creeps.levels do
		check(utf8.len(T.text("strong", true, { camp = level, name = Config.Creeps.levels[level].name })) <= 75, "«Лагерь по силам» коротко: " .. level)
	end
	for _, t in ipairs({ T.text("defense", true), T.text("defense", false), T.text("defense", false, nil, true, true) }) do
		check(string.find(t, "пушк", 1, true) ~= nil and string.find(t, "крепить", 1, true) ~= nil, "«Защитите башню»: и пушка, и укрепление: " .. t)
	end
	check(utf8.len(T.text("defense", true)) <= 75, "«Защитите башню» на телефоне коротко")
	check(utf8.len(T.text("fortify", true)) <= 75, "«Укрепите башню» на телефоне коротко")
	check(at(paid, { campsEmpty = true, pocket = 5 }) == "deposit", "звери побеждены, золото на руках — сначала казна")
end
snap.carry = true
check(T.pick(snap, done) == "carry", "золота в кармане хватает на уровень: к казне, а не в лишний лагерь")
snap.choiceOpen = true
check(T.pick(snap, { intro = true, move = true, fight = true, deposit = true, skill = true }) == "choice", "решение армии важнее")
snap.choiceOpen, snap.carry = false, nil
done.grow = true
-- Реликвии появились — лавка; подсказку убрали по времени — больше не всплывает
snap.shards = 2
check(T.pick(snap, { intro = true, move = true }) == "fight", "осколки пришли раньше зачистки — лавка не мелькает")
snap.pocket = 5
check(T.pick(snap, done) ~= "shop", "золото на руках — сначала казна")
snap.pocket = 0
check(T.pick(snap, done) == "shop", "куски реликвии — лавка")
snap.shopPrice = 3
check(T.pick(snap, done) ~= "shop", "на вещь ещё не хватает — в магазин не зовём")
snap.shards = 3
check(T.pick(snap, done) == "shop" and T.target("shop", true) == nil and T.target("shop", false) == nil, "хватает — в магазин, стрелки в мире нет")
dropped.shop = true
check(T.pick(snap, done, dropped) == nil, "убранная подсказка не возвращается")
check(T.finished(done), "основное пройдено")
check(T.pick(snap, done, dropped) == nil, "больше показывать нечего")
-- Вторая способность и передышка приходят и после основного
snap.level = Config.HeroClasses.unlock.W
check(T.pick(snap, done, dropped) == "skillF", "вторая способность на своём уровне")
done.skillF = true
snap.phase = "pause"
check(T.pick(snap, done, dropped) == "pause", "передышка")

-- Напоминание про карман
check(T.pocketNudge(0, 0, 30, 100) == nil, "пустой карман — молчим")
check(T.pocketNudge(20, 12, 30, 0) == "ready", "карман с казной дают уровень — зовём в казну сразу")
check(T.pocketNudge(20, 0, 30, 100) == nil, "мало золота и не хватает на уровень — молчим")
check(T.pocketNudge(40, 0, 100, 10) == nil, "полный карман, но сдавали недавно — ждём")
check(T.pocketNudge(40, 0, 100, 30) == "heavy", "полный карман давно не сдавали — напоминаем")
check(T.pocketNudge(40, 50, nil, 30) == "heavy", "армия на потолке — только напоминание про карман")
-- Советы первых боёв
do
	local function snapOf(t)
		local s = { novice = true, pocket = 0, gave = 0, pocketIdle = 0, lootIdle = 0, camp = true }
		for k, v in pairs(t) do
			s[k] = v
		end
		return s
	end
	check(T.tip(snapOf({ lootIdle = 44 }), {}) == nil, "совет: 44 секунды без добычи — рано")
	check(T.tip(snapOf({ lootIdle = 45 }), {}) == "forest", "совет: 45 секунд без добычи — в лес")
	check(T.tip(snapOf({ lootIdle = 90 }), { forest = true }) == nil, "совет про лес один раз за матч")
	check(T.tip(snapOf({ lootIdle = 90, camp = false }), {}) == nil, "лагеря зачищены — в лес не зовём")
	local lazy = snapOf({ lootIdle = 90, refuse = 45, cannon = true })
	check(T.tip(lazy, { forest = true }) == "help" and T.tip(lazy, { forest = true, help = true }) == nil, "в лес не пошёл — к пушке, раз в ход")
	check(T.tip(snapOf({ lootIdle = 20, back = 5 }), {}) == "forest" and T.tip(snapOf({ lootIdle = 20, back = 4 }), {}) == nil,
		"звери вернулись — зовём в лес, не дожидаясь 45 секунд")
	check(math.abs(T.readTime("Бейте — 3 зверей") - 3.8) < 1e-6, "время чтения: три секунды и 0,4 на слово")
	check(T.readTime(T.STEPS.fight.title .. " " .. T.text("fight", true, { first = T.FIRST[1] })) >= 7, "«Бейте зверей» успевают прочесть")
	check(T.campHintRead("golem") > 6 and T.campHintRead("wolves") >= 4 and T.campHintRead("wolves") < 5, "длинную подсказку лагеря читают дольше")
	for kind in pairs(T.CAMP_HINTS) do
		check(T.campHintRead(kind) < 10, "подсказку лагеря успевают прочесть, пока она на экране: " .. kind)
	end
	local go = snapOf({ pocket = 14, pocketIdle = 30, lootIdle = 4, moreIdle = 4, more = 2 })
	check(T.tip(go, {}) == "more" and T.tipHolds("more", go), "лагерь зачищен — сразу к следующему, золото подождёт")
	check(T.tip(go, { more = true }) == "small", "к лагерю не пошёл — зовём отнести золото")
	go.pocketIdle = 19
	check(T.tip(go, { more = true }) == nil, "«отнесите золото» — не раньше двадцати секунд")
	go.pocketIdle = 30
	go.moreIdle = 3
	check(T.tip(go, {}) == nil, "сразу после боя даём осмотреться")
	go.moreIdle, go.pause = 4, true
	check(T.tip(go, {}) ~= "more", "в передышке к лагерю не зовём")
	go.pause, go.more = nil, nil
	check(T.tip(go, {}) == "small" and not T.tipHolds("more", go), "лагерей по силам нет — несём золото")
	go.gave = 5
	check(not T.tipHolds("small", go), "первый взнос сделан — «отнесите золото» гаснет")
	go.gave = 0
	check(T.tipHolds("small", go), "ещё ничего не сдал — совет держится")
	go.inCamp = true
	check(T.tip(go, {}) == nil, "посреди боя в лагере сдавать не зовём")
	for level = 1, #Config.Creeps.levels do
		local t = T.pocketText("more", true, { camp = level, name = Config.Creeps.levels[level].name })
		check(utf8.len(t) <= 64 and not string.find(t, "{", 1, true), "зов в следующий лагерь коротко: " .. t)
	end
	lazy.refuse = 44
	check(T.tip(lazy, { forest = true }) == nil, "после совета про лес даём 45 секунд")
	check(T.tip(snapOf({ lootIdle = 90, pause = true }), {}) == nil and T.tip(snapOf({ lootIdle = 9, camp = false, next = 3, pause = true }), {}) == nil,
		"в передышке за ворота не зовём")
	check(T.tip(snapOf({ pocket = 5, pocketIdle = 20, pause = true }), {}) == "small", "в казну зовём и в передышке")
	local rest = snapOf({ lootIdle = 5, camp = false, cannon = true })
	check(T.tip(rest, {}) == "cannon" and T.tip(rest, { cannon = true }) == nil, "звери отдыхают — к пушке, один раз за ход")
	rest.next = 3
	check(T.tip(rest, {}) == "next" and T.tip(rest, { next = true }) == "cannon", "голем по силам — к нему, не пошёл — к пушке")
	check(T.tipHolds("next", rest), "совет про лагерь держится, пока лагерь жив")
	rest.next = nil
	check(not T.tipHolds("next", rest), "лагерь победили — совет гаснет")
	for level = 3, #Config.Creeps.levels do
		check(T.place(Config, 1, "camp" .. level) ~= nil, "есть место лагеря " .. level)
		local t = T.pocketText("next", true, { camp = level, name = Config.Creeps.levels[level].name })
		check(utf8.len(t) <= 64, "совет про лагерь на телефоне в две строки: " .. t)
	end
	check(T.tipHolds("cannon", rest) and not T.tipHolds("cannon", snapOf({ cannon = true })), "звери вернулись — совет про пушку гаснет")
	check(T.tip(snapOf({ lootIdle = 90, novice = false }), {}) == nil, "опытному игроку советов нет")
	local enough = Config.Bot.easyUntilWins
	check(T.novice(0, 0, enough) and T.novice(enough - 1, T.TIP_MATCHES - 1, enough), "проиграл несколько боёв — советы остаются")
	check(not T.novice(enough, enough, enough) and not T.novice(1, T.TIP_MATCHES, enough), "три победы или восемь боёв — советы кончаются")
	check(T.novice(0, T.TIP_MATCHES + 20, enough), "ни одной победы — советы остаются")
	check(T.novice(enough + 1, T.TIP_MATCHES + 5, enough, true) and not T.novice(enough, T.TIP_MATCHES, enough, false), "Средний побеждает подряд — советы вернулись")
	check(T.novice(T.TIP_VETERAN - 1, 60, enough, true) and not T.novice(T.TIP_VETERAN, 60, enough, true), "опытному советы не возвращаем")
	check(T.novice(enough, 60, enough, false, true) and T.novice(T.TIP_VETERAN - 1, 60, enough, false, true)
		and not T.novice(T.TIP_VETERAN, 60, enough, false, true), "первые бои со Средним — с советами")
	check(not T.novice(nil, nil, enough, true, true), "профиль не пришёл — советов нет и со Средним")
	check(not T.novice(nil, nil, enough), "профиль не пришёл — советов нет")
	local PlayerStats = require("../src/shared/PlayerStats")
	local data = { stats = { matches = 5, byMode = { tutorial = { matches = 2, wins = 1 }, bot = { matches = 3, wins = 1 } } } }
	check(PlayerStats.realMatches(data) == 3 and PlayerStats.realWins(data) == 1 and PlayerStats.realMatches({}) == 0, "урок в счёт не идёт")
	check(PlayerStats.botWins({ stats = { byBot = { normal = { wins = 2 } } } }, "normal") == 2 and PlayerStats.botWins(data, "normal") == 0
		and PlayerStats.botWins(nil, "normal") == 0, "победы над Средним")
	check(T.tip(snapOf({ pocket = 5, pocketIdle = 20, lootIdle = 90 }), {}) == "small", "мало золота — всё равно сдать")
	check(T.tip(snapOf({ pocket = 5, pocketIdle = 20, gave = 3 }), {}) == nil, "уже сдавал — про взнос молчим")
	check(T.tip(snapOf({ pocket = 5, pocketIdle = 20, horn = true }), {}) == "horn", "Рог важнее")
	local later = snapOf({ pocket = 5, pocketIdle = 20, lootIdle = 90, horn = true, novice = false, hornNews = true })
	check(T.tip(later, {}) == "horn" and T.tip(later, { horn = true }) == nil, "после советов новичка остаётся один — про Рог, раз за матч")
	later.hornNews = false
	check(T.tip(later, {}) == nil, "опытному про Рог не говорим")
	check(T.hornNews(0) and T.hornNews(T.TIP_VETERAN - 1) and not T.hornNews(T.TIP_VETERAN) and not T.hornNews(nil), "про Рог — до пятнадцати побед")
	check(not T.tipHolds("small", snapOf({})) and not T.tipHolds("forest", snapOf({ pocket = 1 })) and not T.tipHolds("horn", snapOf({})),
		"сделал — совет гаснет")
end
for _, kind in ipairs({ "ready", "heavy", "forest", "small", "next", "cannon", "help", "horn" }) do
	for _, touchMode in ipairs({ false, true }) do
		local t = T.pocketText(kind, touchMode, { gold = 45, level = 3, camp = 3, name = "Каменный голем" })
		check(not string.find(t, "{", 1, true), "в напоминании подставлены числа")
		check(utf8.len(t) <= 110, "напоминание короткое: " .. kind)
		if touchMode then
			check(not string.find(t, " G", 1, true), "в тексте для телефона нет клавиши G")
			check(utf8.len(t) <= 64, "напоминание на телефоне в две строки: " .. kind)
		end
	end
end

-- После урока лобби зовёт в круг режима: название в тексте то же, что на щите круга
do
	local Modes = require("../src/shared/Modes")
	local mode = Modes.get(T.NEXT_MODE)
	check(mode ~= nil and mode.vsBots, "после урока зовём в режим против бота")
	local quoted = "«" .. (mode and mode.name or "?") .. "»"
	for _, t in ipairs({ T.NEXT.pc, T.NEXT.touch }) do
		check(string.find(t, quoted, 1, true) ~= nil, "текст зовёт в круг " .. quoted .. ": " .. t)
	end
	check(utf8.len(T.NEXT.touch) <= 64, "приглашение на телефоне в две строки")
	for _, touchMode in ipairs({ false, true }) do
		check(string.find(T.text("finish", touchMode), "после конца боя", 1, true) ~= nil, "финал говорит, когда будет награда")
	end
	check(T.nextHint({}) == "go", "в лобби зовём в круг")
	check(T.nextHint({ zone = true, panel = true, difficulty = true }) == "pick", "в круге обводим сложность")
	check(T.nextHint({ zone = true, panel = true }) == "go", "в чужом круге показываем нужный")
	check(T.nextHint({ panel = true }) == nil, "открыта другая панель — молчим")
	check(T.nextHint({ guest = true }) == nil, "режим выбирает лидер группы — молчим")
	check(T.nextHint({ away = true }) == nil, "в своём замке и Арене молчим")
end

-- Без выбора бойца обучение не пройдено
check(not T.finished({ intro = true, move = true, fight = true, skill = true, deposit = true }), "нужен выбор бойца")

if failed > 0 then
	print(string.format("tutorial: ошибок %d", failed))
	os.exit(1)
end
print("tutorial: всё в порядке")
