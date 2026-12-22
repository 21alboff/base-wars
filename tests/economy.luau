-- Проверка дохода базы, лавки гоблина и темпа без Studio: luau tests/economy.luau
local Schema = require("../src/shared/ProfileSchema")
local Rules = require("../src/shared/TrialRules")
local Economy = require("../src/shared/Economy")
local Products = require("../src/shared/ShopProducts")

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

-- Лесопилка и рудник
local d = player()
check(Economy.producer(d, "sawmill", NOW) == nil and Economy.collect(d, NOW) == 0, "без зданий дохода нет")
check(Economy.startProducer(d, "sawmill", NOW) and Economy.startProducer(d, "quarry", NOW), "здания поставлены")
check(not Economy.startProducer(d, "sawmill", NOW + 50) and not Economy.startProducer(d, "gold", NOW), "повтор и чужое имя не проходят")
check(Economy.collect(d, NOW + 3600) == 6, "за час 3 + 3")
check(Economy.collect(d, NOW + 3600 + 600) == 0 and Economy.collect(d, NOW + 3600 + 1200) == 2, "дробная часть не пропадает")
check(Economy.producer(d, "sawmill", NOW + 100 * 3600).stored == 24, "предел 8 часов")
check(Economy.collect(d, NOW + 100 * 3600) == 48, "обе вместе до 48")
check(Economy.collect(d, NOW) == 0 and Economy.producer(d, "quarry", NOW).stored == 0, "часы назад ничего не дают и не отнимают")
d = player(1000)
Economy.startProducer(d, "sawmill", NOW)
check(buy(d, "sawmill2", NOW + 2 * 3600), "купить ×2")
check(Economy.producer(d, "sawmill", NOW + 3 * 3600).stored == 12, "до покупки по 3 в час, после по 6")
check(Economy.producer(d, "sawmill", NOW + 99 * 3600).cap == 48, "предел растёт вместе со скоростью")
check(buy(d, "storage", NOW + 3 * 3600) and Economy.producer(d, "sawmill", NOW + 999 * 3600).stored == 72, "склад 12 часов")

-- Покупки
d = player(100)
check(select(2, buy(d, "power2")) == "Не хватает печатей." and d.currencies.seals == 100, "не хватает печатей")
check(select(2, buy(d, "sawmill2")) == "Сначала поставьте здание на своей базе.", "×2 без здания не продаём")
check(not Economy.buy(d, "нет", "нет", "Kingdom", NOW) and not Economy.buy(d, 5, nil, "Kingdom", NOW), "неизвестный товар")
d = player(20000)
check(buy(d, "weapon") and d.trials.weapon == 2 and d.currencies.seals == 19850, "оружие 2 уровня за 150")
check(not Economy.buy(d, "weapon", "weapon2", "Kingdom", NOW) and d.trials.weapon == 2, "старое окно не купит следующий уровень")
d.trials.weaponXp = Rules.weaponNeed(2) / 2
check(Economy.view(d, "weapon", NOW).price == 150, "прокачка наполовину: половина цены")
check(buy(d, "power2") and d.trials.power2 and not buy(d, "power2"), "сила ×2 один раз")
check(buy(d, "dummy") and Rules.dummyMult(d.trials) == 2, "манекен ×2")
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
		check(a.currencies.seals > 0 and string.find(text, "вместо") ~= nil, "повтор возвращает печатями: " .. p.key)
	end
end
for key in pairs(Products) do
	check(listed[key], "лишний ключ в ShopProducts: " .. key)
end
for _, bad in ipairs({ "weapon1", "weapon99", "dummy3", "dummy1", "storage9", "weapon", "looks", "" }) do
	check(Economy.grantPaid(player(), bad, NOW) == false, "неизвестный ключ не выдаём: " .. bad)
end

-- Темп: matches матчей в день, minutes минут у манекена, половина побед, база и повторы в Коридоре.
-- dummyGoal — до какой ступени игрок покупает манекены.
local MatchRewards = require("../src/shared/MatchRewards")
local function pace(matches, minutes, dummyGoal)
	local p = player()
	Economy.startProducer(p, "sawmill", NOW)
	Economy.startProducer(p, "quarry", NOW)
	local played = 0
	for day = 0, 400 do
		local now = NOW + day * DAY
		for i = 1, matches do
			played += 1
			MatchRewards.grantMatch(p, played % 2 == 0 and "win" or "lose", "bot", now, "m" .. played, "Kingdom")
		end
		Economy.collect(p, now + 8 * 3600)
		Economy.collect(p, now + 16 * 3600)
		for _ = 1, 4 do
			for hall = 1, math.min(p.trials.weapon, p.trials.reached) do
				Schema.addCurrency(p, "seals", Rules.recordWin(p.trials, hall, 30, p.unlocks.unitSkins, "Kingdom", now).seals)
			end
		end
		for hits = 1, minutes * Rules.XP_PER_MINUTE do
			Rules.hitDummy(p.trials, "light", 1, now)
		end
		while p.trials.dummy < dummyGoal and p.trials.weapon > p.trials.dummy and buy(p, "dummy", now) do
		end
		while (p.trials.dummy >= dummyGoal or p.trials.weapon <= p.trials.dummy) and p.trials.weapon < Rules.MaxWeapon and buy(p, "weapon", now) do
		end
		if p.trials.weapon == Rules.MaxWeapon then
			return day + 1, played
		end
	end
	return math.huge, played
end
print("Матчей в день | минут манекена | манекен до | дней до 10 уровня | матчей")
for _, c in ipairs({ { 3, 0, 1 }, { 3, 10, 1 }, { 3, 10, 3 }, { 3, 10, 6 }, { 1, 10, 3 }, { 0, 10, 3 } }) do
	local days, played = pace(c[1], c[2], c[3])
	print(string.format("%d | %d | ×%d | %s | %d", c[1], c[2], Rules.DummyMults[c[3]], tostring(days), played))
	check(days >= 5 and days <= 40, "темп в разумных пределах")
end

if failed == 0 then
	print("Экономика: все проверки пройдены")
else
	print("Экономика: ошибок " .. failed)
	error("есть ошибки")
end
