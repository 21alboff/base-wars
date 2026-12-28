-- Проверка дохода базы, лавки гоблина и темпа без Studio: luau tests/economy.luau
local Schema = require("../src/shared/ProfileSchema")
local Rules = require("../src/shared/TrialRules")
local Economy = require("../src/shared/Economy")
local Products = require("../src/shared/ShopProducts")
local MatchRewards = require("../src/shared/MatchRewards")

local failed = 0
local function check(ok, text)
	if not ok then
		failed += 1
		print("ОШИБКА: " .. text)
	end
end
local DAY = 86400
local NOW = 20000 * DAY + 100
local function player(seals)
	local d = Schema.defaults()
	d.currencies.seals = seals or 0
	return d
end
local function buy(d, id, now)
	local s = Economy.view(d, id, now or NOW)
	return Economy.buy(d, id, s.key, "Kingdom", now or NOW)
end

-- Казна замка: лесопилка, рудник, склад
local H = 3600
local d = player()
check(Economy.castle(d, "Kingdom", NOW).rate == 0 and Economy.collect(d, "Kingdom", NOW) == 0, "без зданий дохода нет")
check(Economy.startProducer(d, "Kingdom", "sawmill", NOW) and Economy.startProducer(d, "Kingdom", "quarry", NOW), "здания поставлены")
check(not Economy.startProducer(d, "Kingdom", "sawmill", NOW + 50) and not Economy.startProducer(d, "Kingdom", "gold", NOW)
	and not Economy.startProducer(d, "Nobody", "sawmill", NOW), "повтор и чужие имена не проходят")
check(Economy.collect(d, "Kingdom", NOW + H) == 6 and Economy.castle(d, "Kingdom", NOW + H).coins == 6, "за час 3 + 3 монеты")
check(Economy.collect(d, "Kingdom", NOW + H + 300) == 0 and Economy.collect(d, "Kingdom", NOW + H + 600) == 1, "дробная часть не пропадает")
check(Economy.castle(d, "Kingdom", NOW + 100 * H).stored == 48, "предел 8 часов")
check(Economy.collect(d, "Kingdom", NOW + 100 * H) == 48 and Economy.collect(d, "Kingdom", NOW) == 0
	and Economy.collect(d, "Kingdom", NOW + 100 * H) == 0, "часы назад: за то же время второй раз не платим")
check(d.currencies.seals == 0 and Economy.castle(d, "Pirates", NOW + 100 * H).coins == 0, "монеты не печати и не в чужом замке")
d = player(1000)
Economy.startProducer(d, "Kingdom", "sawmill", NOW)
check(buy(d, "sawmill2", NOW + 2 * H), "купить ×2")
check(Economy.castle(d, "Kingdom", NOW + 3 * H).stored == 12, "до покупки по 3 в час, после по 6")
check(buy(d, "storage", NOW + 3 * H) and Economy.castle(d, "Kingdom", NOW + 999 * H).stored == 72, "склад 12 часов")

-- Постройки за монеты, скидка за готовый замок
local PLOTS = {}
for i = 1, 7 do
	PLOTS[i] = { id = "p" .. i }
end
check(#Economy.PlotCost == 8 and #Economy.PlotRate == 8, "цены на все места локации")
d = player(5000)
Economy.startProducer(d, "Kingdom", "sawmill", NOW)
check(not Economy.buildPlot(d, "Kingdom", PLOTS, "p1", NOW) and d.currencies.seals == 5000, "печатями здания не строятся")
d.base.castles.Kingdom.coins = 100000
for i = 1, 7 do
	check(Economy.buildPlot(d, "Kingdom", PLOTS, "p" .. i, NOW), "здание " .. i)
end
check(not Economy.buildPlot(d, "Kingdom", PLOTS, "p1", NOW) and not Economy.buildPlot(d, "Kingdom", PLOTS, "нет", NOW), "второй раз не построить")
check(d.base.finished.Kingdom and Economy.castle(d, "Kingdom", NOW).rate == 3 + 49, "замок готов, доход 52 в час")
check(Economy.plotOffer(d, "Kingdom", PLOTS, "p1").discount == 0 and Economy.plotOffer(d, "Pirates", PLOTS, "p1").price == 102, "скидка 15% в другом замке")
d.base.finished = { Midnight = true, Temple = true, Pirates = true, Kingdom = true }
check(math.abs(Economy.plotOffer(d, "Kingdom", PLOTS, "p1").discount - 0.45) < 1e-9, "скидка не больше 45%")
local old = player()
old.base.built["Kingdom.p2"] = true
Economy.syncCastle(old, "Kingdom", PLOTS, NOW)
check(Economy.castle(old, "Kingdom", NOW + H).stored == 4, "здание, купленное раньше, тоже приносит доход")

-- Первый день новичка: квест, первое здание, премия, второе через час-два, но не сразу и не наращивая доход
for _, race in ipairs({ "Kingdom", "Pirates" }) do
	local n = player()
	Economy.startProducer(n, race, "sawmill", NOW)
	Economy.startProducer(n, race, "quarry", NOW)
	Economy.questReward(n, race, NOW)
	local ok, _, bonus = Economy.buildPlot(n, race, PLOTS, "p1", NOW)
	check(ok and bonus == Economy.FIRST_BUILD_COINS and Economy.castle(n, race, NOW).coins == bonus, "премия за первое здание")
	check(not Economy.buildPlot(n, race, PLOTS, "p2", NOW), "второе здание не даром")
	local wait = (Economy.PlotCost[2] - bonus) / Economy.castle(n, race, NOW).rate
	check(wait >= 1 and wait <= 2, "второе здание через час-два: " .. wait)
	Economy.collect(n, race, NOW + 2 * H)
	local ok2, _, again = Economy.buildPlot(n, race, PLOTS, "p2", NOW + 2 * H)
	check(ok2 and again == nil, "за второе здание премии нет")
end

-- Обмен: 10 к 1, общий предел в день
d = player()
for _, race in ipairs({ "Kingdom", "Pirates" }) do
	Economy.startProducer(d, race, "sawmill", NOW)
	d.base.castles[race].coins = 405
end
check(Economy.exchange(d, NOW, "Pirates") == 0 and Economy.exchangeOffer(d, NOW).locked and d.base.castles.Pirates.coins == 405, "до первого здания обмен закрыт")
d.base.built["Kingdom.p1"] = true
check(Economy.exchangeOffer(d, NOW, "Pirates").locked and Economy.exchange(d, NOW, "Pirates") == 0 and Economy.exchangeOffer(d, NOW).seals == 40, "в замке без зданий обмен закрыт, даже если в другом они есть")
do
	local e = Schema.deepCopy(d)
	check(Economy.exchange(e, NOW) == 40 and e.base.castles.Pirates.coins == 405 and e.base.castles.Kingdom.coins == 5, "общий обмен не трогает казну замка без зданий")
end
d.base.built["Pirates.p1"] = true
check(not Economy.exchangeOffer(d, NOW).locked and Economy.exchange(d, NOW, "Pirates") == 40 and d.base.castles.Pirates.coins == 5 and d.base.castles.Kingdom.coins == 405, "обмен одной казны")
check(Economy.exchange(d, NOW) == 20 and d.base.castles.Kingdom.coins == 205 and d.currencies.seals == 60, "на все замки вместе не больше 60")
check(Economy.exchange(d, NOW) == 0 and Economy.exchangeOffer(d, NOW).left == 0, "предел на сегодня")
check(Economy.exchange(d, NOW + DAY) == 20 and Economy.exchange(d, NOW) == 0, "завтра снова, часы назад предел не сбрасывают")
d = player(Schema.Currencies.seals.max)
d.base.built["Kingdom.p1"] = true
Economy.startProducer(d, "Kingdom", "sawmill", NOW)
d.base.castles.Kingdom.coins = 100
check(Economy.exchange(d, NOW) == 0 and d.base.castles.Kingdom.coins == 100, "у потолка печатей монеты не сгорают")

-- Обмен не берёт больше, чем было на кнопке: окно обещало 1 печать, а запрос дошёл уже после полуночи (отчёт dot 226)
d = player(0)
d.base.built["Kingdom.p1"] = true
Economy.startProducer(d, "Kingdom", "sawmill", NOW)
d.base.castles.Kingdom.coins = 1000
check(Economy.exchange(d, NOW, "Kingdom", 59) == 59 and Economy.exchangeOffer(d, NOW, "Kingdom").seals == 1, "до предела осталась одна печать")
check(Economy.exchange(d, NOW + DAY, "Kingdom", 1) == 1 and d.base.castles.Kingdom.coins == 400, "после полуночи ушло 10 монет, а не 410")
for _, junk in ipairs({ 0, -5, 0.5, 0 / 0, "60", true, {} }) do
	check(Economy.exchange(d, NOW + DAY, "Kingdom", junk) == 0, "мусор вместо числа печатей")
end
check(d.base.castles.Kingdom.coins == 400 and Economy.exchange(d, NOW + DAY, "Kingdom", math.huge) == 40, "больше, чем есть, не выдаётся")

-- Покупки
d = player(100)
check(select(2, buy(d, "power2")) == "Не хватает печатей." and d.currencies.seals == 100, "не хватает печатей")
check(select(2, buy(d, "sawmill2")) == "Сначала поставьте здание на своей базе.", "×2 без здания не продаём")
check(not Economy.buy(d, "нет", "нет", "Kingdom", NOW) and not Economy.buy(d, 5, nil, "Kingdom", NOW), "неизвестный товар")
d = player(20000)
check(not Economy.buy(d, "weapon", "weapon2", "Kingdom", NOW) and Economy.view(d, "weapon", NOW) == nil and d.trials.weapon == 1, "уровни оружия не продаются")
check(buy(d, "power2") and d.trials.power2 and not buy(d, "power2"), "сила ×2 один раз")
check(not buy(d, "dummy4") and Rules.dummyMult(d.trials) == 1, "манекены по порядку")
check(buy(d, "dummy2") and Rules.dummyMult(d.trials) == 2 and not buy(d, "dummy2"), "манекен ×2 один раз")
check(buy(d, "dummy4") and Rules.dummyMult(d.trials) == 4, "манекен ×4")
check(not Economy.ownsBase(d, "Pirates") and Economy.ownsBase(d, "Kingdom"), "сначала открыто Королевство")
check(buy(d, "base_Pirates") and Economy.ownsBase(d, "Pirates") and not Economy.ownsBase(d, "Temple"), "куплена одна база")
check(buy(d, "looks") and next(d.unlocks.banners) ~= nil, "облик через путь наград")
for _ = 1, Economy.BOOST_MAX do
	check(buy(d, "stone"), "точильный камень")
end
check(not buy(d, "stone") and d.trials.stones == Economy.BOOST_MAX, "запас бустов ограничен")

-- Предложение дня: один раз в день, цена ниже, после покупки новой скидки нет до завтра
d = player(20000)
Economy.rollDeal(d, NOW)
local deal = d.shop.deal
check(deal.id ~= "" and Economy.view(d, deal.id, NOW).full ~= nil, "скидка выбрана")
local v = Economy.view(d, deal.id, NOW)
check(v.price == math.ceil(v.full * Economy.DEAL_SHARE), "цена ниже на четверть")
local first = deal.id
check(not Economy.buy(d, first, v.key, "Kingdom", NOW + DAY, v.price) and d.currencies.seals == 20000, "скидка кончилась: по полной цене без согласия не продаём")
check(buy(d, first), "купить со скидкой")
Economy.rollDeal(d, NOW + 60)
check(deal.id == first and Economy.view(d, first, NOW + 60).full == nil, "вторая скидка сегодня не появилась")
Economy.rollDeal(d, NOW + DAY)
check(deal.day == Schema.dayNumber(NOW + DAY), "завтра новая")
check(Economy.view(d, deal.id, NOW + 3 * DAY).full == nil, "вчерашняя скидка не действует")

-- Robux: у каждого ключа есть место для номера, выдача срабатывает всегда
local listed = {}
print("Товары за Robux (ключ | название | цена):")
for _, p in ipairs(Economy.robuxList()) do
	print(string.format("  %-14s | %-28s | %d", p.key, p.name, p.robux))
	listed[p.key] = true
	check(Products[p.key] ~= nil, "нет места для номера: " .. p.key)
	local a = player()
	check(Economy.grantPaid(a, p.key, NOW) and a.currencies.seals == 0, "оплаченное выдано: " .. p.key)
	local _, text = Economy.grantPaid(a, p.key, NOW)
	if p.key ~= "stone" and p.key ~= "elixir" then
		check(a.currencies.seals == 0 and a.trials.stones == math.ceil(p.robux / 25) and string.find(text, "вместо") ~= nil, "повтор даёт камни, а не печати: " .. p.key)
	end
end
-- Наборы: дешевле, чем по отдельности, выдают весь состав, печатей и уровней оружия внутри нет
for _, set in ipairs(Economy.Sets) do
	listed[set.id] = true
	check(Products[set.id] ~= nil, "нет места для номера: " .. set.id)
	local a = player()
	local view = Economy.setView(a, set)
	check(set.robux < view.full and not view.owned and not view.locked, "набор выгоднее: " .. set.id)
	check(Economy.grantPaid(a, set.id, NOW) and a.currencies.seals == 0 and a.trials.weapon == 1, "набор выдан: " .. set.id)
	check(Economy.setView(a, set).owned, "второй раз не продаётся: " .. set.id)
	for _, part in ipairs(set.parts) do
		check(Economy.hasPaid(a, part.key) ~= false, "в наборе не выдано " .. part.key)
	end
	for _, part in ipairs(set.parts) do
		local look = MatchRewards.SetOnly[part.key]
		if look then
			check(not listed[part.key] and Products[part.key] == nil, "облик набора отдельно не продаётся: " .. part.key)
			check(MatchRewards.worldLook(a).CosFrame == look.unlock, "купленная рамка сразу надета")
			check(MatchRewards.equip(a, "frame", "") and MatchRewards.worldLook(a).CosFrame == nil, "купленную рамку можно снять")
		end
	end
	local b = player()
	Economy.grantPaid(b, set.parts[1].key, NOW)
	check(Economy.setView(b, set).locked ~= nil, "за уже купленное второй раз не платят: " .. set.id)
end
-- Печати за Robux: чем больше, тем выгоднее, но купить товар прямо за Robux никогда не дороже, чем через печати
local best = 0
for _, pack in ipairs(Economy.SealPacks) do
	listed[pack.id] = true
	check(Products[pack.id] ~= nil, "нет места для номера: " .. pack.id)
	local a = player(5)
	check(Economy.grantPaid(a, pack.id, NOW) and Economy.grantPaid(a, pack.id, NOW) and a.currencies.seals == 5 + 2 * pack.seals, "печати выданы, повторно тоже: " .. pack.id)
	check(pack.seals / pack.robux > best, "больше печатей, лучше цена: " .. pack.id)
	best = pack.seals / pack.robux
end
for _, it in ipairs(Economy.Items) do
	local s = it.state(player())
	if s.robux and s.price then
		check(s.price / best >= s.robux - 0.5, string.format("через печати дешевле, чем за Robux: %s, %.1f против %d", it.id, s.price / best, s.robux))
	end
end
local numbers = {}
for key, id in pairs(Products) do
	check(id == 0 or not numbers[id], "номер товара повторяется: " .. key)
	numbers[id] = true
	check(listed[key], "лишний ключ в ShopProducts: " .. key)
end
for _, bad in ipairs({ "weapon2", "weapon99", "dummy", "dummy3", "dummy1", "storage9", "weapon", "looks", "" }) do
	check(Economy.grantPaid(player(), bad, NOW) == false, "неизвестный ключ не выдаём: " .. bad)
end

-- Темп: matches матчей в день, minutes минут у манекена, половина побед, база и повторы на Арене.
-- dummyGoal — до какой ступени игрок покупает манекены.
local function pace(matches, minutes, dummyGoal)
	local p = player()
	p.base.built["Kingdom.p1"] = true -- без единого здания обмен закрыт
	Economy.startProducer(p, "Kingdom", "sawmill", NOW)
	Economy.startProducer(p, "Kingdom", "quarry", NOW)
	local played = 0
	for day = 0, 400 do
		local now = NOW + day * DAY
		for i = 1, matches do
			played += 1
			MatchRewards.grantMatch(p, played % 2 == 0 and "win" or "lose", "bot", now, "m" .. played, "Kingdom")
		end
		-- худший случай для экономики: игрок не строит, а меняет все монеты
		Economy.collect(p, "Kingdom", now + 8 * 3600)
		Economy.collect(p, "Kingdom", now + 16 * 3600)
		Economy.exchange(p, now + 16 * 3600)
		for _ = 1, 4 do
			for hall = 1, math.min(p.trials.weapon, p.trials.reached) do
				Schema.addCurrency(p, "seals", Rules.recordWin(p.trials, hall, 30, p.unlocks.unitSkins, "Kingdom", now).seals)
			end
		end
		for hits = 1, minutes * 155 do -- серия без пауз: около 155 обычных ударов в минуту
			Rules.hitDummy(p.trials, Rules.weaponDamage(p.trials.weapon, p.trials.power2), now)
		end
		while p.trials.dummy < dummyGoal and buy(p, "dummy" .. Rules.DummyMults[p.trials.dummy + 1], now) do
		end
		if p.trials.weapon == Rules.MaxWeapon then
			return day + 1, played
		end
	end
	return math.huge, played
end
print("Матчей в день | минут манекена | манекен до | дней до 10 уровня | матчей")
for _, c in ipairs({ { 3, 10, 1 }, { 3, 10, 3 }, { 3, 10, 6 }, { 1, 10, 6 }, { 3, 30, 6 }, { 0, 10, 3 } }) do
	local days, played = pace(c[1], c[2], c[3])
	print(string.format("%d | %d | ×%d | %s | %d", c[1], c[2], Rules.DummyMults[c[3]], tostring(days), played))
	check(days >= 3 and days <= 60, "темп в разумных пределах")
end

-- Темп замков: сбор дважды в день, все монеты в постройки
do
	local p = player()
	local day = 0
	for n, race in ipairs({ "Kingdom", "Midnight", "Temple", "Pirates" }) do
		local from = day
		Economy.startProducer(p, race, "sawmill", NOW + day * DAY)
		Economy.startProducer(p, race, "quarry", NOW + day * DAY)
		while not p.base.finished[race] do
			Economy.collect(p, race, NOW + day * DAY + 8 * H)
			Economy.collect(p, race, NOW + day * DAY + 16 * H)
			for _, plot in ipairs(PLOTS) do
				if not p.base.built[race .. "." .. plot.id] and not Economy.buildPlot(p, race, PLOTS, plot.id, NOW + day * DAY + 16 * H) then
					break
				end
			end
			day += 1
		end
		print(string.format("Замок %d построен за %d дней, всего %d", n, day - from, day))
		check(day - from >= 5 and day - from <= 25, "темп замка " .. n)
	end
end

-- Тестовый режим: хватает на все постройки всех замков и всю прокачку, настоящий профиль не тронут
do
	local TestMode = require("../src/shared/TestMode")
	local Races = require("../src/shared/Races")
	local real = player(5)
	real.lastRace = "Temple"
	local t = TestMode.copy(real, false, NOW)
	check(real.currencies.seals == 5 and next(real.base.castles) == nil and real.trials.reached ~= t.trials.reached, "настоящий профиль не тронут")
	check(Rules.canStart(t.trials, #Rules.Levels), "залы открыты")
	check(t.trials.weapon == Rules.MaxWeapon and real.trials.weapon == 1, "оружие Арены наивысшее, настоящее прежнее")
	local plots = {}
	for i = 1, #Economy.PlotCost do
		plots[i] = { id = "p" .. i }
	end
	for _, race in ipairs(Races.Order) do
		if race ~= Races.Default then
			check(Economy.buy(t, "base_" .. race, "base_" .. race, race, NOW), "база " .. race .. " куплена")
		end
		for _, p in ipairs(plots) do
			check(Economy.buildPlot(t, race, plots, p.id, NOW), "построено " .. race .. p.id)
			TestMode.refill(t, NOW)
		end
		check(t.base.castles[race].coins == TestMode.COINS and t.base.finished[race], "замок готов, монеты не кончились")
	end
	for _ = 1, 3 do
		check(Economy.exchange(t, NOW) == Economy.EXCHANGE_CAP, "обмен без дневного предела")
		TestMode.refill(t, NOW)
	end
	local fresh = TestMode.copy(real, true, NOW)
	check(fresh.lastRace == "Temple" and next(fresh.base.quests) == nil and fresh.trials.weapon == 1, "копия с нуля")
end

if failed == 0 then
	print("Экономика: все проверки пройдены")
else
	print("Экономика: ошибок " .. failed)
	error("есть ошибки")
end
