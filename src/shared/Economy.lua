-- ModuleScript "Economy" -> ReplicatedStorage.Shared
-- Печати вне матча и лавка гоблина в лобби: монеты замков, товары, цены, предложение дня.
-- Все цены и темп лежат здесь, их можно менять без правок другого кода. Без обращений к Roblox: tests/economy.luau.
--
-- Правила (решения ilias, 22.12):
--   * главный доход это матчи (MatchRewards); Арена и база приносят намного меньше;
--   * манекены и бусты работают только на Арене, в матчах все равны; уровни оружия не продаются (ilias, 23.12);
--   * печати продаются и за Robux (просьба ilias, 28.12), случайных наборов нет;
--   * базы рас, кроме Королевства, покупаются; играть любой расой в матче можно сразу.
--
-- Все функции, которые меняют data, зовите внутри Profiles.update. now — os.time().

local Schema, TrialRules, MatchRewards, Races, Looks
if script then
	Schema = require(script.Parent:WaitForChild("ProfileSchema"))
	TrialRules = require(script.Parent:WaitForChild("TrialRules"))
	MatchRewards = require(script.Parent:WaitForChild("MatchRewards"))
	Races = require(script.Parent:WaitForChild("Races"))
	Looks = require(script.Parent:WaitForChild("BuildingLooks"))
else
	Schema = require("./" .. "ProfileSchema")
	TrialRules = require("./" .. "TrialRules")
	MatchRewards = require("./" .. "MatchRewards")
	Races = require("./" .. "Races")
	Looks = require("./" .. "BuildingLooks")
end

local Economy = {}

------------------------------------------------------------------
-- Монеты замка (выбор ilias, 22.12): у замка каждой расы своя казна
------------------------------------------------------------------
-- Лесопилка, рудник и здания замка приносят его монеты, они тратятся только на постройки этого же замка.
-- Лишнее меняется на печати с общим дневным пределом на все замки, поэтому прокачанные замки не заменяют матчи.
-- Наём работника входит в цену здания. rate: монет в час.
Economy.Producers = {
	sawmill = { name = "Лесопилка", rate = 3, double = "sawmill2" },
	quarry = { name = "Каменоломня", rate = 3, double = "quarry2" },
}
Economy.ProducerOrder = { "sawmill", "quarry" }
Economy.StorageHours = { 8, 12, 16 } -- сколько часов копится на складе 1, 2 и 3 уровня
-- Цена и доход зданий по порядку в списке plots локации: первое самое дешёвое
Economy.PlotCost = { 120, 130, 220, 400, 700, 1100, 1500, 1800 }
Economy.PlotRate = { 3, 4, 5, 7, 9, 10, 11, 12 }
Economy.FINISHED_DISCOUNT = 0.15 -- скидка на постройки за каждый другой полностью построенный замок
Economy.FINISHED_MAX = 0.45
Economy.COINS_PER_SEAL = 10
Economy.EXCHANGE_CAP = 60 -- печатей в день из обмена, на все замки вместе

local COINS_MAX = 10000000

-- Монеты за сданный квест базы, один раз на каждую базу. Сумму можно менять: сейчас ровно на первое здание, чтобы
-- построить его сразу. Повторно не получить: HomeQuest.finish срабатывает на каждой базе один раз.
Economy.QUEST_COINS = 120
function Economy.questReward(data, race, now)
	local c = Economy.openCastle(data, race, now)
	c.coins = math.min(COINS_MAX, c.coins + Economy.QUEST_COINS)
end

-- Премия управляющего за первое здание базы, один раз на базу: второе здание (130) доступно через час-два, а не
-- через 15 часов. Постоянный доход не растёт. Сумму можно менять, выдаёт её Economy.buildPlot.
Economy.FIRST_BUILD_COINS = 115

-- Казна замка: { coins, bank, since, extra, sawmill = true, quarry = true }.
-- bank — накоплено в зданиях и ещё не собрано, extra — доход купленных зданий в час.
local function castleOf(data, race)
	return data.base.castles[race]
end

-- Казна замка race; если её ещё нет, заводит пустую
function Economy.openCastle(data, race, now)
	local c = data.base.castles[race]
	if not c then
		c = { coins = 0, bank = 0, since = now, extra = 0 }
		data.base.castles[race] = c
	end
	return c
end

local function rateOf(data, c)
	local rate = c.extra
	for id, p in pairs(Economy.Producers) do
		if c[id] then
			rate += p.rate * (data.shop.owned[p.double] and 2 or 1)
		end
	end
	return rate
end

local function capOf(data, c)
	return rateOf(data, c) * Economy.StorageHours[math.clamp(data.shop.storage, 1, #Economy.StorageHours)]
end

-- Сколько накоплено к моменту now. Часы, ушедшие назад, ничего не отнимают.
local function storedOf(data, c, now)
	local hours = math.max(0, now - c.since) / 3600
	return math.min(math.max(c.bank, capOf(data, c)), c.bank + hours * rateOf(data, c))
end

-- Пересчитать накопленное по старой скорости перед тем, как скорость или склад изменятся
local function settleCastle(data, c, now)
	c.bank = storedOf(data, c, now)
	c.since = math.max(c.since, now) -- часы сервера ушли назад: за то же время второй раз не платим
end
local function settle(data, now)
	for _, c in pairs(data.base.castles) do
		settleCastle(data, c, now)
	end
end

-- Лесопилка или рудник поставлены в замке race: с этого момента копят. Повторный вызов ничего не меняет.
function Economy.startProducer(data, race, id, now)
	if not Races.isValid(race) or not Economy.Producers[id] then
		return false
	end
	local c = Economy.openCastle(data, race, now)
	if c[id] then
		return false
	end
	settleCastle(data, c, now)
	c[id] = true
	return true
end

-- Есть ли здание хотя бы в одном замке
local function hasProducer(data, id)
	for _, c in pairs(data.base.castles) do
		if c[id] then
			return true
		end
	end
	return false
end

-- Казна для табличек: { coins, stored, cap, rate, sawmill, quarry }. У замка, где ещё ничего нет, все числа 0.
function Economy.castle(data, race, now)
	local c = castleOf(data, race)
	if not c then
		return { coins = 0, stored = 0, cap = 0, rate = 0, sawmill = false, quarry = false }
	end
	return { coins = c.coins, stored = math.floor(storedOf(data, c, now)), cap = capOf(data, c), rate = rateOf(data, c),
		sawmill = c.sawmill == true, quarry = c.quarry == true }
end

-- Собрать накопленное в казну замка. Дробный остаток не пропадает. Возвращает, сколько монет прибавилось.
function Economy.collect(data, race, now)
	local c = castleOf(data, race)
	if not c then
		return 0
	end
	settleCastle(data, c, now)
	local whole = math.floor(c.bank)
	c.bank -= whole
	local before = c.coins
	c.coins = math.min(COINS_MAX, before + whole)
	return c.coins - before
end

local function builtKey(race, id)
	return race .. "." .. id
end

local function plotIndex(plots, id)
	for i, p in ipairs(plots) do
		if p.id == id then
			return i
		end
	end
	return nil
end

-- Цена здания в монетах этого замка, доход в час и скидка (0..FINISHED_MAX). plots — список мест локации расы.
function Economy.plotOffer(data, race, plots, id)
	local i = plotIndex(plots, id)
	if not i then
		return nil
	end
	local others = 0
	for other in pairs(data.base.finished) do
		if other ~= race then
			others += 1
		end
	end
	local discount = math.min(Economy.FINISHED_MAX, others * Economy.FINISHED_DISCOUNT)
	return { price = math.ceil(Economy.PlotCost[i] * (1 - discount) - 1e-6), rate = Economy.PlotRate[i], discount = discount }
end

-- Сверить доход замка с тем, что в нём построено (здания могли купить до появления монет). Зовётся при постройке базы.
function Economy.syncCastle(data, race, plots, now)
	local extra, all = 0, #plots > 0
	for i, p in ipairs(plots) do
		if data.base.built[builtKey(race, p.id)] then
			extra += Economy.PlotRate[i]
		else
			all = false
		end
	end
	local c = castleOf(data, race)
	if c or extra > 0 then
		c = Economy.openCastle(data, race, now)
		if c.extra ~= extra then
			settleCastle(data, c, now)
			c.extra = extra
		end
	end
	if all then
		data.base.finished[race] = true
	end
end

-- Построить здание за монеты замка. Возвращает true, nil, премия (если это первое здание базы) или false, причина.
function Economy.buildPlot(data, race, plots, id, now)
	local offer = Economy.plotOffer(data, race, plots, id)
	if not offer then
		return false, "Такого здания здесь нет."
	elseif data.base.built[builtKey(race, id)] then
		return false, "Это здание уже стоит."
	end
	local c = castleOf(data, race)
	local have = c and c.coins or 0
	if have < offer.price then
		return false, string.format("Не хватает монет замка: нужно %d, в казне %d.", offer.price, have)
	end
	local first = true
	for _, p in ipairs(plots) do
		first = first and not data.base.built[builtKey(race, p.id)]
	end
	c.coins -= offer.price
	if first then
		c.coins = math.min(COINS_MAX, c.coins + Economy.FIRST_BUILD_COINS)
	end
	data.base.built[builtKey(race, id)] = true
	Economy.syncCastle(data, race, plots, now)
	return true, nil, first and Economy.FIRST_BUILD_COINS or nil
end

-- Стоит ли в замке race хотя бы одно купленное здание
local function hasBuilding(data, race)
	for key in pairs(data.base.built) do
		if string.sub(key, 1, #race + 1) == race .. "." then
			return true
		end
	end
	return false
end

-- Обмен монет на печати: { seals = сколько печатей выйдет сейчас, left = сколько ещё можно сегодня }.
-- race — казна одного замка; без него монеты всех замков.
-- Казна замка, где ещё нет ни одного здания, не меняется: иначе можно отдать монеты за квест (questReward), на
-- которые ставится его первое здание (отчёт dot 154). locked: так закрыты все замки, о которых спросили.
Economy.EXCHANGE_LOCKED = "Обмен откроется после первого здания"
function Economy.exchangeOffer(data, now, race)
	local locked = true
	local e = data.base.exchange
	local left = Economy.EXCHANGE_CAP - (Schema.dayNumber(now) > e.day and 0 or e.seals)
	local seals = 0
	for _, id in ipairs(Races.Order) do
		local c = castleOf(data, id)
		if (race == nil or race == id) and hasBuilding(data, id) then
			locked = false
			seals += c and math.floor(c.coins / Economy.COINS_PER_SEAL) or 0
		end
	end
	return { locked = locked, seals = locked and 0 or math.clamp(seals, 0, math.max(0, left)), left = math.max(0, left) }
end

-- Обменять всё, что можно. Возвращает, сколько печатей прибавилось. Монеты списываются только за выданные печати.
-- limit — сколько печатей обещала кнопка: больше не меняем, даже если в полночь открылся новый дневной предел
-- (отчёт dot 226). Число приходит от клиента, поэтому мусор вместо него значит «ничего». nil — без ограничения.
function Economy.exchange(data, now, race, limit)
	local want = Economy.exchangeOffer(data, now, race).seals
	if limit ~= nil then
		want = type(limit) == "number" and limit >= 1 and math.min(want, math.floor(limit)) or 0
	end
	local before = data.currencies.seals
	local got = (Schema.addCurrency(data, "seals", want) or before) - before
	if got <= 0 then
		return 0
	end
	local e = data.base.exchange
	local day = Schema.dayNumber(now)
	if day > e.day then
		e.day, e.seals = day, 0
	end
	e.seals += got
	local rest = got
	for _, id in ipairs(Races.Order) do
		local c = castleOf(data, id)
		if c and (race == nil or race == id) and hasBuilding(data, id) then
			local n = math.min(rest, math.floor(c.coins / Economy.COINS_PER_SEAL))
			c.coins -= n * Economy.COINS_PER_SEAL
			rest -= n
		end
	end
	return got
end

------------------------------------------------------------------
-- Базы рас
------------------------------------------------------------------
function Economy.ownsBase(data, race)
	return race == Races.Default or data.base.owned[race] == true
end

------------------------------------------------------------------
-- Товары
------------------------------------------------------------------
Economy.Sections = {
	{ id = "weapon", name = "Арена" },
	{ id = "base", name = "База" },
}

-- Цены лестниц: [уровень] = печати, Robux
Economy.DummyPrice = { [2] = 200, [3] = 450, [4] = 750, [5] = 1100, [6] = 1500 } -- по ступеням TrialRules.DummyMults
Economy.DummyRobux = { [2] = 49, [3] = 99, [4] = 149, [5] = 199, [6] = 249 }
Economy.StoragePrice = { [2] = 250, [3] = 500 }
Economy.StorageRobux = { [2] = 49, [3] = 99 }
Economy.BASE_PRICE = 1200
Economy.BASE_ROBUX = 299
Economy.STONE_ROBUX = 25
Economy.BOOST_MAX = 5 -- сколько одинаковых бустов можно держать в запасе
Economy.DEAL_SHARE = 0.75 -- предложение дня: доля обычной цены

-- Каждый товар: id, section, state(data) -> { key, name, note, price?, robux?, owned?, locked? }.
-- key — что именно продаётся сейчас (например "storage2"): по нему же названы товары Robux в ShopProducts.
-- give(data, now) выдаёт следующую ступень. deal = true: может стать предложением дня.
local Items = {}
local byId = {}
local function item(def)
	table.insert(Items, def)
	byId[def.id] = def
end

item({
	id = "power2", section = "weapon", deal = true,
	state = function(data)
		return { key = "power2", name = "Сила ×2 навсегда", note = "На Арене и манекене урон ×2. В группе сила по слабейшему. В матчах не действует",
			price = 1500, robux = 399, owned = data.trials.power2 }
	end,
	give = function(data)
		data.trials.power2 = true
	end,
})
-- Манекены видны все сразу и берутся по порядку: каждый заменяет прежний на месте бойца
for rank = 2, #TrialRules.DummyMults do
	local mult = TrialRules.DummyMults[rank]
	item({
		id = "dummy" .. mult, section = "weapon", deal = true,
		state = function(data)
			local have = data.trials.dummy
			return { key = "dummy" .. mult, name = "Манекен ×" .. mult,
				note = string.format("Урон по нему засчитывается в прокачку оружия ×%d", mult),
				price = Economy.DummyPrice[rank], robux = Economy.DummyRobux[rank], owned = have >= rank,
				locked = have < rank - 1 and "Сначала манекен ×" .. TrialRules.DummyMults[rank - 1] or nil }
		end,
		give = function(data)
			data.trials.dummy = math.max(data.trials.dummy, rank)
		end,
	})
end

for _, id in ipairs(Economy.ProducerOrder) do
	local p = Economy.Producers[id]
	item({
		id = p.double, section = "base", deal = true,
		state = function(data)
			return { key = p.double, name = p.name .. " ×2", note = string.format("Во всех замках: %d монет в час вместо %d", p.rate * 2, p.rate),
				price = 400, robux = 149, owned = data.shop.owned[p.double] == true,
				locked = not hasProducer(data, id) and "Сначала поставьте здание на своей базе" or nil }
		end,
		give = function(data, now)
			settle(data, now)
			data.shop.owned[p.double] = true
		end,
	})
end
item({
	id = "storage", section = "base", deal = true,
	state = function(data)
		local rank = data.shop.storage + 1
		local hours = Economy.StorageHours[rank]
		if not hours then
			return { name = "Большой склад", note = "Самый большой склад", owned = true }
		end
		return { key = "storage" .. rank, name = "Склад на " .. hours .. " часов",
			note = string.format("Монеты замков копятся без вас %d часов вместо %d", hours, Economy.StorageHours[rank - 1]),
			price = Economy.StoragePrice[rank], robux = Economy.StorageRobux[rank],
			locked = not hasProducer(data, "sawmill") and not hasProducer(data, "quarry") and "Нужна лесопилка или каменоломня" or nil }
	end,
	give = function(data, now)
		settle(data, now)
		data.shop.storage += 1
	end,
})
local BASE_NAMES = { Midnight = "База Детей Полуночи", Temple = "База Лотоса", Pirates = "База пиратов" }
for _, race in ipairs(Races.Order) do
	if race ~= Races.Default then
		item({
			id = "base_" .. race, section = "base", deal = true, race = race,
			state = function(data)
				return { key = "base_" .. race, name = BASE_NAMES[race] or ("База: " .. Races.get(race).name),
					note = "Новый остров. Квест на него даст гоблин-управляющий рядом", price = Economy.BASE_PRICE,
					robux = Economy.BASE_ROBUX, owned = Economy.ownsBase(data, race) }
			end,
			give = function(data)
				data.base.owned[race] = true
			end,
		})
	end
end

-- Облики зданий своей базы: фасады и интерьеры (Shared.BuildingLooks). Ставят их у стола архитектора в главной башне
for _, l in ipairs(Looks.list(Races.Order)) do
	item({
		id = l.id, section = "base", kind = l.part, race = l.race, building = l.building,
		state = function(data)
			return { key = l.id, name = l.title, note = "Только внешний вид. Поставить можно у стола архитектора в главной башне",
				price = l.price, robux = l.robux, owned = Looks.owns(data, l.id),
				locked = not Economy.ownsBase(data, l.race) and "Сначала откройте эту базу" or nil }
		end,
		give = function(data)
			data.shop.owned[l.id] = true
			data.base.buildings[l.id] = true -- купленное сразу стоит, обычный вид можно вернуть у стола
		end,
	})
end

item({
	id = "looks", section = "base",
	state = function(data)
		local n = MatchRewards.nextPaid(data)
		if not n then
			return { name = "Путь наград", note = "Все облики пути собраны", owned = true }
		end
		return { key = "looks_" .. n.id, name = n.name, note = "Следующая награда пути, только внешний вид. Надеть можно в инвентаре", price = n.price }
	end,
	-- выдача и списание у пути наград свои: Economy.buy зовёт MatchRewards.claim
})

item({
	id = "stone", section = "weapon",
	state = function(data)
		return { key = "stone", name = "Точильный камень", price = 100, robux = Economy.STONE_ROBUX,
			note = string.format("Урон по манекену засчитывается вдвойне, %d минут с первого удара. В запасе: %d",
				TrialRules.STONE_SECONDS / 60, data.trials.stones),
			locked = data.trials.stones >= Economy.BOOST_MAX and "Запас полон" or nil }
	end,
	give = function(data)
		data.trials.stones += 1
	end,
})
item({
	id = "elixir", section = "weapon",
	state = function(data)
		return { key = "elixir", name = "Эликсир спокойствия", price = 40, robux = 15,
			note = string.format("+%d секунд до ярости босса. Выпивается сам против нового босса. В запасе: %d",
				TrialRules.ELIXIR_SECONDS, data.trials.elixirs),
			locked = data.trials.elixirs >= Economy.BOOST_MAX and "Запас полон" or nil }
	end,
	give = function(data)
		data.trials.elixirs += 1
	end,
})
Economy.Items = Items

------------------------------------------------------------------
-- Предложение дня: один товар дешевле, у каждого игрока свой, выбирается раз в день
------------------------------------------------------------------
function Economy.dayOf(now)
	return Schema.dayNumber(now)
end

-- key запоминается вместе с товаром: купил его, и до завтра новой скидки нет
function Economy.rollDeal(data, now)
	local day = Schema.dayNumber(now)
	local deal = data.shop.deal
	if deal.day >= day then
		return
	end
	local pool = {}
	for _, it in ipairs(Items) do
		if it.deal then
			local s = it.state(data)
			if not s.owned and not s.locked then
				table.insert(pool, { id = it.id, key = s.key })
			end
		end
	end
	deal.day = day
	local pick = #pool > 0 and pool[day % #pool + 1] or nil
	deal.id, deal.key = pick and pick.id or "", pick and pick.key or ""
end

-- Что показать в лавке: state товара плюс id, section, race и, если действует скидка, full (цена без неё)
function Economy.view(data, id, now)
	local it = byId[id]
	if not it then
		return nil
	end
	local s = it.state(data)
	s.id, s.section, s.race = it.id, it.section, it.race
	local deal = data.shop.deal
	if s.price and not s.owned and deal.id == id and deal.key == s.key and deal.day == Schema.dayNumber(now) then
		s.full = s.price
		s.price = math.max(1, math.ceil(s.price * Economy.DEAL_SHARE))
	end
	return s
end

-- Покупка за печати. key — что игрок видел в окне: если товар уже другой, не продаём вслепую.
-- Возвращает true, название; или false, причина для игрока.
-- maxPrice — цена, которую игрок видел: дороже (скидка дня кончилась) без его согласия не продаём.
function Economy.buy(data, id, key, race, now, maxPrice)
	local s = type(id) == "string" and Economy.view(data, id, now)
	if not s then
		return false, "Такого товара нет."
	elseif s.owned then
		return false, "Это у вас уже есть."
	elseif s.key ~= key then
		return false, "Товар обновился, посмотрите ещё раз."
	elseif s.locked then
		return false, s.locked .. "."
	elseif maxPrice and s.price > maxPrice then
		return false, "Цена изменилась, посмотрите ещё раз."
	end
	if id == "looks" then
		return MatchRewards.claim(data, MatchRewards.nextPaid(data).id, race)
	end
	if not Schema.spendCurrency(data, "seals", s.price) then
		return false, "Не хватает печатей."
	end
	byId[id].give(data, now)
	return true, s.name
end

------------------------------------------------------------------
-- Покупки за Robux
------------------------------------------------------------------
-- Наборы: постоянный состав, только за Robux, случайного внутри нет. part.key — ключ обычного товара.
-- mode: для Арены, для базы или для всех режимов. cover — живая обложка (SetCover): чем дороже набор, тем эпичнее. Уровней оружия тут нет, и силы в матчах набор не даёт.
-- part.key из MatchRewards.SetOnly — облик, которого отдельно не купить. Состав и цены утвердил ilias 28.12.2026. Пока номер набора в ShopProducts 0, вкладки «Наборы» в лавке нет.
------------------------------------------------------------------
Economy.SetModes = { { id = "weapon", name = "Только для Арены" }, { id = "base", name = "Только для базы" }, { id = "all", name = "Для всех режимов" } }
Economy.Sets = {
	{ id = "set_arena", mode = "weapon", name = "Набор гладиатора", robux = 199, cover = "arena", parts = { { key = "dummy2" }, { key = "dummy4" }, { key = "stone", n = 5 } } },
	{ id = "set_base", mode = "base", name = "Набор хозяина", robux = 249, cover = "base", parts = { { key = "sawmill2" }, { key = "quarry2" }, { key = "storage2" } } },
	{ id = "set_all", mode = "all", name = "Набор покорителя", robux = 499, cover = "night", parts = { { key = "power2" }, { key = "base_Midnight" }, { key = "frame_conqueror" } } },
}

-- Печати за Robux. Одна печать тут не дешевле, чем в товарах с ценой в Robux: напрямую брать никогда не дороже (tests/economy.luau).
Economy.SealPacks = {
	{ id = "seals_100", seals = 100, robux = 49, name = "Горсть печатей", stage = "Reward_Seals_1", cover = "seals1" },
	{ id = "seals_500", seals = 500, robux = 199, name = "Мешочек печатей", stage = "Reward_Seals_2", cover = "seals2" },
	{ id = "seals_1500", seals = 1500, robux = 559, name = "Сундук печатей", stage = "Reward_Seals_3", cover = "seals3" },
}

-- Что показать в лавке: parts = { { key, name, n, item } }, full — цена тех же товаров по отдельности (без обликов, которые есть только в наборе),
-- owned — всё постоянное уже есть, locked — есть часть: второй раз за неё платить не предлагаем.
function Economy.setView(data, set)
	local v = { id = set.id, name = set.name, robux = set.robux, full = 0, parts = {} }
	local have, lasting = 0, 0
	local fresh = {}
	for _, p in ipairs(Economy.robuxList()) do
		fresh[p.key] = p
	end
	for _, part in ipairs(set.parts) do
		local good, n = fresh[part.key] or MatchRewards.SetOnly[part.key], part.n or 1
		v.full += (good.robux or 0) * n -- облик только из набора отдельной цены не имеет
		local owned = Economy.hasPaid(data, part.key)
		if owned ~= nil then
			lasting += 1
			have += owned and 1 or 0
		end
		table.insert(v.parts, { key = part.key, name = good.name, n = n, owned = owned == true })
	end
	v.owned = lasting > 0 and have == lasting
	v.locked = have > 0 and not v.owned and "Часть набора у вас уже есть" or nil
	return v
end

-- Есть ли у игрока купленное навсегда; nil — товар расходуется (камень, эликсир)
function Economy.hasPaid(data, key)
	local mult = tonumber(string.match(key, "^dummy(%d+)$"))
	local storage = tonumber(string.match(key, "^storage(%d+)$"))
	local look = MatchRewards.SetOnly[key]
	if look then
		return Schema.isUnlocked(data, look.kind, look.unlock)
	elseif mult then
		return data.trials.dummy >= (table.find(TrialRules.DummyMults, mult) or math.huge)
	elseif storage then
		return data.shop.storage >= storage
	elseif key == "stone" or key == "elixir" then
		return nil
	end
	return byId[key].state(data).owned == true
end

------------------------------------------------------------------
-- Все ключи товаров, которые можно продавать за Robux: { key, name, robux } по порядку.
-- По этому списку создаются товары в кабинете (Shared.ShopProducts).
function Economy.robuxList()
	local out = {}
	local function add(key, name, robux)
		table.insert(out, { key = key, name = name, robux = robux })
	end
	for rank = 2, #TrialRules.DummyMults do
		add("dummy" .. TrialRules.DummyMults[rank], "Манекен ×" .. TrialRules.DummyMults[rank], Economy.DummyRobux[rank])
	end
	for rank = 2, #Economy.StorageHours do
		add("storage" .. rank, "Склад на " .. Economy.StorageHours[rank] .. " часов", Economy.StorageRobux[rank])
	end
	local blank = Schema.defaults()
	for _, it in ipairs(Items) do
		local s = it.state(blank)
		if s.robux and not string.match(it.id, "^dummy") and it.id ~= "storage" then
			add(s.key, s.name, s.robux)
		end
	end
	return out
end

-- Выдать оплаченное. Деньги уже списаны Roblox, поэтому товар выдаётся всегда: если игрок за это время
-- получил его сам, вместо товара приходят точильные камни на ту же сумму Robux (печати приходят только за покупку печатей).
-- Предел запаса бустов здесь не действует: оплаченное не должно пропасть. Возвращает true и текст, или false.
function Economy.grantPaid(data, key, now)
	local function instead(robux)
		local n = math.max(1, math.ceil(robux / Economy.STONE_ROBUX))
		data.trials.stones += n
		return true, string.format("Это у вас уже было, вместо покупки: точильных камней %d", n)
	end
	for _, pack in ipairs(Economy.SealPacks) do
		if pack.id == key then
			Schema.addCurrency(data, "seals", pack.seals)
			return true, string.format("%s, %d шт.", pack.name, pack.seals)
		end
	end
	for _, set in ipairs(Economy.Sets) do
		if set.id == key then
			for _, part in ipairs(set.parts) do
				for _ = 1, part.n or 1 do
					Economy.grantPaid(data, part.key, now)
				end
			end
			return true, set.name
		end
	end
	local mult = tonumber(string.match(key, "^dummy(%d+)$"))
	local dummyRank = mult and table.find(TrialRules.DummyMults, mult)
	if dummyRank and dummyRank > 1 then
		if data.trials.dummy >= dummyRank then
			return instead(Economy.DummyRobux[dummyRank])
		end
		data.trials.dummy = dummyRank
		return true, "Манекен ×" .. mult
	end
	local storage = tonumber(string.match(key, "^storage(%d+)$"))
	if storage and Economy.StoragePrice[storage] then
		if data.shop.storage >= storage then
			return instead(Economy.StorageRobux[storage])
		end
		settle(data, now)
		data.shop.storage = storage
		return true, "Склад на " .. Economy.StorageHours[storage] .. " часов"
	end
	local look = MatchRewards.SetOnly[key]
	if look then
		if Schema.isUnlocked(data, look.kind, look.unlock) then
			return instead(1) -- своей цены у облика нет
		end
		Schema.unlock(data, look.kind, look.unlock)
		MatchRewards.equip(data, look.slot, look.unlock) -- куплено только что: сразу видно над героем
		return true, look.name
	end
	local it = byId[key]
	if not it or not it.give or it.id == "storage" then
		return false
	end
	local s = it.state(data)
	if s.owned then
		return instead(s.robux)
	end
	it.give(data, now)
	return true, s.name
end

return Economy
