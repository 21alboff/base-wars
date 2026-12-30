-- Проверки серверного модуля Profiles (загрузка, итоги до загрузки, выход). Запускает tests/profiles_server.py.
local failed = 0
local function check(ok, text)
	if not ok then
		failed += 1
		print("ОШИБКА: " .. text)
	end
end
local WIN = MatchRewards.SEALS.win + MatchRewards.FIRST_OF_DAY

local function stored(id)
	local r = memory.data["p_" .. id]
	return r and r.data, r and r.lock
end
local function lockBy(id, data, age)
	memory.data["p_" .. id] = { data = data, lock = { session = "other", job = "other", t = os.time() - (age or 0) } }
end
local function join(id)
	local p = newPlayer(id)
	Players.PlayerAdded:Fire(p)
	return p
end
local function leave(p)
	p.Parent = nil
	Players.PlayerRemoving:Fire(p)
end
local function finish(p, match)
	return Profiles.finishMatch(p, "win", "bot", match, false, { mode = "bot", gold = 10 })
end

-- Хранилище не получено ни при запуске сервера, ни с первой попытки: профиль всё равно загружается (отчёт dot 251)
do
	check(storeFails == 1, "сервер запустился без хранилища")
	memory.data["p_40"] = { data = Schema.migrate(nil) }
	memory.data["p_40"].data.currencies.seals = 90
	local p = join(40)
	advance(5)
	check(storeFails == 0 and Profiles.status(p) == "ok" and Profiles.get(p).currencies.seals == 90, "хранилище получено позже")
	leave(p)
	advance(1)
end

-- Обычный вход, матч, выход
do
	local p = join(1)
	local out = finish(p, "a")
	check(out ~= nil and Profiles.get(p).currencies.seals == WIN, "обычный матч начислен")
	leave(p)
	advance(1)
	local data, lock = stored(1)
	check(data and data.currencies.seals == WIN and lock == nil, "после выхода всё записано, метка снята")
end

-- Отложенный из-за сбоя итог досчитан при следующем входе
do
	local real = MatchRewards.grantMatch
	MatchRewards.grantMatch = function() error("сбой") end
	local p = join(2)
	check(finish(p, "b").deferred == true, "итог отложен")
	leave(p)
	advance(1)
	MatchRewards.grantMatch = real
	local again = join(2)
	check(Profiles.get(again).currencies.seals == WIN and #Profiles.get(again).rewards.deferred == 0, "досчитан при входе")
	leave(again)
	advance(1)
	check(stored(2).currencies.seals == WIN, "и записан")
end

-- Матч закончился, пока профиль грузится
do
	lockBy(3, nil, 170) -- чужая метка станет брошенной через 10 секунд
	local p = join(3)
	check(Profiles.get(p) == nil and finish(p, "c") == nil, "профиль ещё грузится")
	advance(20)
	check(Profiles.status(p) == "ok" and Profiles.get(p).currencies.seals == WIN, "итог внесён после загрузки")
	check(finish(p, "c") == nil and Profiles.get(p).currencies.seals == WIN, "тот же матч второй раз не засчитан")
	leave(p)
	advance(1)
	check(stored(3).currencies.seals == WIN, "и записан")
end

-- Игрок ушёл, пока профиль грузится: итог всё равно записан, метка снята
do
	lockBy(4, nil, 170)
	local p = join(4)
	finish(p, "d")
	leave(p)
	advance(20)
	local data, lock = stored(4)
	check(data and data.currencies.seals == WIN and lock == nil, "итог ушедшего записан")
end

-- Профиль занят дольше ожидания: временная копия, потом настоящий профиль с итогом матча
do
	local old = Schema.migrate(nil)
	old.currencies.seals = 500
	lockBy(5, old)
	local p = join(5)
	local stop = false
	task.spawn(function() -- другой сервер жив и обновляет метку
		while not stop do
			task.wait(30)
			if not stop then
				memory.data["p_5"].lock.t = os.time()
			end
		end
	end)
	advance(70)
	check(Profiles.status(p) == "readonly", "пока только для чтения: " .. tostring(Profiles.status(p)))
	check(finish(p, "e") ~= nil, "карточка по временной копии есть")
	check(stored(5).currencies.seals == 500, "чужой профиль не тронут")
	stop = true
	memory.data["p_5"].lock = nil
	advance(90)
	check(Profiles.status(p) == "ok" and Profiles.get(p).currencies.seals == 500 + WIN,
		"настоящий профиль загружен вместе с итогом: " .. tostring(Profiles.get(p).currencies.seals))
	leave(p)
	advance(1)
	check(stored(5).currencies.seals == 500 + WIN, "и записан")
end

-- saveBeforeMove ждёт записи, поэтому идёт в своём потоке
local function moveSave(p, seconds)
	local result
	task.spawn(function()
		result = Profiles.saveBeforeMove({ p })
	end)
	advance(seconds)
	return result
end

-- Чужой сервер держит профиль, пока не позовут stop()
local function holdLock(id, seals)
	local old = Schema.migrate(nil)
	old.currencies.seals = seals
	lockBy(id, old)
	local held = true
	task.spawn(function()
		while held do
			task.wait(30)
			if held then
				memory.data["p_" .. id].lock.t = os.time()
			end
		end
	end)
	return function()
		held = false
		memory.data["p_" .. id].lock = nil
	end
end

-- Профиль занят, игрок доиграл и вышел до догрузки: итог ждёт в ящике до следующего входа (отчёт dot 131)
do
	local release = holdLock(31, 500)
	local p = join(31)
	advance(70)
	for _ = 1, 12 do
		finish(p, "g") -- повторы одного итога не вытесняют следующий
	end
	Profiles.sendReward(p, finish(p, "h"))
	check(sent[#sent][3].later == true, "карточка говорит, что награды начислят позже")
	check(moveSave(p, 1) == true, "итоги записаны до переноса")
	leave(p)
	advance(1)
	check(stored(31).currencies.seals == 500 and select(2, stored(31)).session == "other", "чужие данные и метка целы")
	release()
	local again = join(31)
	local want = 500 + WIN + MatchRewards.SEALS.win
	check(Profiles.get(again).currencies.seals == want and Profiles.get(again).stats.matches == 2,
		"оба матча начислены при входе: " .. tostring(Profiles.get(again).currencies.seals))
	leave(again)
	advance(1)
	check(stored(31).currencies.seals == want and memory.data["p_31"].inbox == nil, "записано, ящик пуст")
	local third = join(31)
	check(Profiles.get(third).currencies.seals == want, "третий вход ничего не добавляет")
	leave(third)
	advance(1)
end

-- Итог пришёл в ящик, когда профиль уже открыт здесь: вносится при автосохранении
do
	local p = join(32)
	advance(1)
	memory.data["p_32"].inbox = { { key = "far:1", result = "win", mode = "bot", now = os.time(), info = { mode = "bot" } } }
	advance(130)
	check(Profiles.get(p).currencies.seals == WIN and memory.data["p_32"].inbox == nil, "итог с другого сервера внесён, ящик пуст")
	leave(p)
	advance(1)
	check(stored(32).currencies.seals == WIN, "и записан один раз")
end

-- Мусор в ящике не мешает ни дописать итог, ни внести его, и убирается следующей записью
do
	local item = { key = "far:2", result = "win", mode = "bot", now = os.time(), info = { mode = "bot" } }
	memory.data["p_35"] = { inbox = { "мусор", { result = "win" }, { key = 7 } } }
	local store = SessionStore.new({ store = memory, now = os.time })
	check(store:post("p_35", { item }) and #memory.data["p_35"].inbox == 1, "итог дописан, мусор отброшен")
	table.insert(memory.data["p_35"].inbox, 1, { result = "win" })
	local p = join(35)
	check(Profiles.get(p).currencies.seals == WIN, "итог рядом с мусором внесён")
	leave(p)
	advance(1)
	check(stored(35).currencies.seals == WIN and memory.data["p_35"].inbox == nil, "ящик очищен")
end

-- Ящик полон: непоместившийся итог не выдаётся за сохранённый, повтор уже лежащего — успех (отчёт dot 141)
do
	local store = SessionStore.new({ store = memory, now = os.time, inboxMax = 2 })
	local function item(key)
		return { key = key, result = "win", mode = "bot", now = os.time(), info = { mode = "bot" } }
	end
	check(store:post("p_36", { item("a"), item("b") }) == true, "два итога поместились")
	check(store:post("p_36", { item("b"), item("c") }) == false and #memory.data["p_36"].inbox == 2, "третий не принят")
	check(store:post("p_36", { item("a") }) == true, "повтор лежащего — успех")
end

-- Хранилище не отвечало при входе и ожило: профиль догружается, матч не потерян
do
	local old = Schema.migrate(nil)
	old.currencies.seals = 100
	memory.data["p_33"] = { data = old }
	local real = memory.UpdateAsync
	memory.UpdateAsync = function() error("хранилище лежит") end
	local p = join(33)
	advance(20)
	check(Profiles.status(p) == "readonly" and Profiles.isBusy(p), "временная копия после ошибки")
	finish(p, "i")
	advance(40)
	memory.UpdateAsync = real
	advance(120)
	check(Profiles.status(p) == "ok" and Profiles.get(p).currencies.seals == 100 + WIN,
		"после ошибки профиль догружен с итогом: " .. tostring(Profiles.get(p).currencies.seals))
	leave(p)
	advance(1)
	check(stored(33).currencies.seals == 100 + WIN, "и записан")
end

-- Хранилище лежит, игрок доиграл и вышел: итог попадает в ящик, когда оно оживёт
do
	local real = memory.UpdateAsync
	memory.UpdateAsync = function() error("хранилище лежит") end
	local p = join(34)
	advance(20)
	finish(p, "j")
	check(moveSave(p, 20) == false, "до переноса записать не удалось")
	leave(p)
	advance(30)
	memory.UpdateAsync = real
	advance(120)
	local again = join(34)
	check(Profiles.get(again).currencies.seals == WIN, "итог дождался входа: " .. tostring(Profiles.get(again).currencies.seals))
	leave(again)
	advance(1)
end

-- Выбранный замок (раса): сохранённый ставится при входе, выбор игрока важнее, занятый профиль не путает
do
	local other = Races.Order[2] == Races.Default and Races.Order[1] or Races.Order[2]
	local third
	for _, id in ipairs(Races.Order) do
		if id ~= Races.Default and id ~= other then
			third = id
		end
	end
	local new = join(21)
	advance(1)
	check(new:GetAttribute("Race") == Races.Default, "новичок получает расу по умолчанию")

	local saved = Schema.migrate(nil)
	saved.lastRace = other
	memory.data["p_22"] = { data = saved }
	local p = join(22)
	advance(1)
	check(p:GetAttribute("Race") == other, "сохранённая раса при входе: " .. tostring(p:GetAttribute("Race")))

	-- занят другим сервером: временно расы нет, после догрузки — сохранённая или выбранная за это время
	for id, chosen in pairs({ [23] = false, [24] = third }) do
		local old = Schema.migrate(nil)
		old.lastRace = other
		lockBy(id, old)
		local b = join(id)
		local stop = false
		task.spawn(function()
			while not stop do
				task.wait(30)
				if not stop then
					memory.data["p_" .. id].lock.t = os.time()
				end
			end
		end)
		advance(70)
		check(Profiles.isBusy(b) and b:GetAttribute("Race") == nil, "профиль занят: раса не подменяется")
		if chosen then
			b:SetAttribute("Race", chosen)
		end
		stop = true
		memory.data["p_" .. id].lock = nil
		advance(90)
		local want = chosen or other
		check(b:GetAttribute("Race") == want and Profiles.get(b).lastRace == want, "после догрузки раса " .. want .. ": " .. tostring(b:GetAttribute("Race")))
		leave(b)
		advance(1)
	end
end

-- Класс героя: выбранный игроком возвращается при следующем входе, маг по умолчанию выбором не считается (отчёт dot 497)
do
	local function enter(id, brought)
		local p = join(id)
		p:SetAttribute("HeroClass", p:GetAttribute("HeroClass") or "mage") -- как Heroes.onPlayer
		Heroes.setClass(p, brought)
		return p
	end
	local function pick(p, class) -- как ChooseClass в Heroes
		p:SetAttribute("ClassPicked", class)
		p:SetAttribute("HeroClass", class)
	end
	local function away(p)
		leave(p)
		advance(1)
	end
	local p = enter(71)
	advance(1)
	check(p:GetAttribute("HeroClass") == "mage" and Profiles.get(p).lastClass == nil, "новичок: маг, выбор не записан")
	pick(p, "rogue")
	away(p)
	check(stored(71).lastClass == "rogue", "выбранный класс записан")
	p = enter(71)
	advance(1)
	check(p:GetAttribute("HeroClass") == "rogue", "на следующий день тот же класс: " .. tostring(p:GetAttribute("HeroClass")))
	away(p)
	p = enter(71, "necro")
	advance(1)
	check(p:GetAttribute("HeroClass") == "necro" and Profiles.get(p).lastClass == "rogue", "класс из комнаты матча важнее сохранённого")
	away(p)
	p = enter(71, "mage")
	advance(1)
	check(p:GetAttribute("HeroClass") == "mage" and Profiles.get(p).lastClass == "rogue", "маг из комнаты остаётся магом")
	pick(p, "mage")
	away(p)
	check(stored(71).lastClass == "mage", "мага выбрал сам: записан")

	local bad = Schema.migrate(nil)
	bad.lastClass = "order"
	memory.data["p_72"] = { data = bad }
	p = enter(72)
	advance(1)
	check(p:GetAttribute("HeroClass") == "mage", "негодный класс не ставится")
	away(p)

	-- профиль занят другим сервером: после догрузки сохранённый класс, выбранный за это время или прежний в бою
	for id, case in pairs({ [73] = "", [74] = "picked", [75] = "arena" }) do
		local old = Schema.migrate(nil)
		old.lastClass = "rogue"
		lockBy(id, old)
		local b = enter(id)
		local stop = false
		task.spawn(function()
			while not stop do
				task.wait(30)
				if not stop then
					memory.data["p_" .. id].lock.t = os.time()
				end
			end
		end)
		advance(70)
		check(Profiles.isBusy(b), "профиль занят")
		if case == "picked" then
			pick(b, "necro")
		elseif case == "arena" then
			b:SetAttribute("InTrials", true)
		end
		stop = true
		memory.data["p_" .. id].lock = nil
		advance(90)
		local want = case == "picked" and "necro" or case == "arena" and "mage" or "rogue"
		local kept = case == "picked" and "necro" or "rogue"
		check(b:GetAttribute("HeroClass") == want and Profiles.get(b).lastClass == kept, "после догрузки " .. case .. ": " .. b:GetAttribute("HeroClass"))
		away(b)
	end
end

-- Урок пройден, пока профиль занят другим сервером: отметка попадает в настоящий профиль. А кто прошёл его
-- раньше, тому после догрузки урок снова не предлагают
for id, before in pairs({ [31] = false, [32] = true }) do
	local old = Schema.migrate(nil)
	old.tutorial.done = before
	lockBy(id, old)
	local b = join(id)
	local stop = false
	task.spawn(function()
		while not stop do
			task.wait(30)
			if not stop then
				memory.data["p_" .. id].lock.t = os.time()
			end
		end
	end)
	advance(70)
	check(Profiles.isBusy(b), "профиль занят")
	if not before then
		tutorialEvent.OnServerEvent:Fire(b, "done")
	end
	check(b:GetAttribute("IntroSeen") == nil, "по временной копии слайды первого входа не показываем")
	stop = true
	memory.data["p_" .. id].lock = nil
	advance(90)
	check(b:GetAttribute("TutorialDone") == true, "после догрузки урок пройден")
	check(b:GetAttribute("IntroSeen") == false, "настоящий профиль пришёл, слайдов игрок не видел")
	advance(2)
	tutorialEvent.OnServerEvent:Fire(b, "intro")
	check(b:GetAttribute("IntroSeen") == true, "слайды пролистаны")
	leave(b)
	advance(1)
	check(stored(id).tutorial.done == true, "и это записано")
	check(stored(id).tutorial.step == 1, "слайды второй раз не покажем")
end

-- Лавка гоблина: покупка за печати записана сразу, повтор и спам не списывают
do
	local p = join(50)
	advance(1)
	local data = Profiles.get(p)
	data.currencies.seals = 450
	local function reply()
		for i = #sent, 1, -1 do
			if sent[i][1] == "Request" and sent[i][2] == p then
				return sent[i][3]
			end
		end
	end
	check(data.shop.deal.day == Economy.dayOf(os.time()), "предложение дня выбрано при входе")
	data.shop.deal.id = "" -- скидка сбила бы числа ниже
	shopEvent.OnServerEvent:Fire(p, "buy", "dummy2", "dummy2", 1, 200)
	check(reply().ok and reply().request == 1 and data.trials.dummy == 2 and data.currencies.seals == 250, "манекен куплен")
	check(stored(50).trials.dummy == 2, "покупка сразу записана")
	shopEvent.OnServerEvent:Fire(p, "buy", "dummy4", "dummy4", 2, 450)
	check(not reply().ok and data.trials.dummy == 2, "второй запрос подряд отклонён")
	advance(1)
	shopEvent.OnServerEvent:Fire(p, "buy", "dummy2", "dummy2", 3, 200)
	check(not reply().ok and data.currencies.seals == 250, "тот же манекен второй раз не продаётся")
	for _, junk in ipairs({ {}, 5, true, 0 / 0 }) do
		advance(1)
		shopEvent.OnServerEvent:Fire(p, "buy", junk, junk, junk)
		shopEvent.OnServerEvent:Fire(p, "buy", junk, junk, 4, junk)
		advance(1)
		shopEvent.OnServerEvent:Fire(p, "buy", "stone", "stone", 5, type(junk) ~= "number" and junk or 0 / 0)
	end
	check(data.currencies.seals == 250, "мусор ничего не покупает")

	-- повтор того же запроса расходника спустя время не списывает второй раз
	data.currencies.seals = 350
	for _ = 1, 3 do
		advance(1)
		shopEvent.OnServerEvent:Fire(p, "buy", "stone", "stone", 6, 100)
	end
	check(data.currencies.seals == 250 and data.trials.stones == 1, "повтор запроса: одно списание")
	data.trials.stones = 0

	-- обмен монет замков на печати
	advance(1)
	shopEvent.OnServerEvent:Fire(p, "exchange", nil, nil, 7, 9)
	check(not reply().ok and reply().request == 7, "без монет обмена нет")
	Economy.startProducer(data, "Kingdom", "sawmill", os.time())
	data.base.castles.Kingdom.coins = 95
	advance(1)
	shopEvent.OnServerEvent:Fire(p, "exchange", nil, nil, 8, 9)
	check(not reply().ok and data.currencies.seals == 250 and data.base.castles.Kingdom.coins == 95, "до первого здания обмен закрыт")
	data.base.built["Kingdom.mill"] = true
	advance(1)
	shopEvent.OnServerEvent:Fire(p, "exchange", nil, nil, 9, 9)
	check(reply().ok and data.currencies.seals == 259 and stored(50).base.castles.Kingdom.coins == 5, "95 монет: 9 печатей, 5 осталось")
	Schema.spendCurrency(data, "seals", 9)

	-- Robux: одна оплата выдаётся один раз и записывается
	table.insert(Players.list, p)
	local receipt = { PlayerId = 50, ProductId = 9003, PurchaseId = "r1" }
	check(Marketplace.ProcessReceipt(receipt) == "granted" and data.trials.stones == 1, "камень за Robux выдан")
	check(Marketplace.ProcessReceipt(receipt) == "granted" and data.trials.stones == 1, "повтор той же оплаты не выдаёт второй раз")
	check(stored(50).trials.stones == 1, "и записан")
	check(Marketplace.ProcessReceipt({ PlayerId = 50, ProductId = 9002, PurchaseId = "r2" }) == "granted"
		and data.currencies.seals == 250 and data.trials.stones == 3, "манекен уже есть: вместо него камни, печатей за Robux нет")
	check(Marketplace.ProcessReceipt({ PlayerId = 50, ProductId = 1, PurchaseId = "r3" }) == "notYet", "неизвестный товар ждёт")
	check(Marketplace.ProcessReceipt({ PlayerId = 51, ProductId = 9003, PurchaseId = "r4" }) == "notYet", "игрока нет: оплата ждёт")
	table.clear(Players.list)
	leave(p)
	advance(1)

	-- занятый профиль: печати на временной копии не тратятся
	lockBy(52, nil, 0)
	local busy = join(52)
	advance(120)
	check(Profiles.isBusy(busy), "профиль занят")
	Profiles.get(busy).currencies.seals = 1000
	shopEvent.OnServerEvent:Fire(busy, "buy", "power2", "power2", 1, 9999)
	shopEvent.OnServerEvent:Fire(busy, "buy", "dummy2", "dummy2", 2)
	check(Profiles.get(busy).currencies.seals == 1000 and Profiles.get(busy).trials.dummy == 1, "на временной копии не продаём")
	leave(busy)
	advance(1)
end

-- Тестовый режим: копия с бесконечной валютой, настоящий прогресс и хранилище не меняются
do
	local p = join(60)
	Profiles.update(p, function(d)
		d.currencies.seals = 70
		d.trials.weapon = 2
	end)
	check(Profiles.setTest(p, true), "режим включён")
	local t = Profiles.get(p)
	check(t.currencies.seals == TestMode.SEALS and t.trials.weapon == 10 and Profiles.status(p) == "offline", "копия настоящего прогресса")
	for i, key in ipairs({ "dummy2", "dummy4", "dummy6", "dummy8", "dummy10", "power2", "stone" }) do
		advance(1)
		shopEvent.OnServerEvent:Fire(p, "buy", key, key, i, 1e6)
	end
	check(t.trials.dummy == 6 and t.trials.power2 and t.trials.stones >= 1 and t.currencies.seals == TestMode.SEALS, "покупки до конца, печати не кончаются")
	finish(p, "test")
	advance(70) -- прошло автосохранение
	check(stored(60).currencies.seals == 70 and stored(60).trials.weapon == 2 and stored(60).stats.wins == 0, "записан только настоящий прогресс")
	table.insert(Players.list, p)
	check(Marketplace.ProcessReceipt({ PlayerId = 60, ProductId = 9003, PurchaseId = "t1" }) == "granted"
		and stored(60).trials.stones == 1, "оплаченное за Robux идёт в настоящий прогресс")
	table.clear(Players.list)
	check(Profiles.setTest(p, true, true) and Profiles.get(p).trials.weapon == 1 and next(Profiles.get(p).base.quests) == nil, "с нуля")
	check(Profiles.setTest(p, false) and Profiles.get(p).currencies.seals == 70 and Profiles.status(p) == "ok", "выключен: прогресс на месте")
	Profiles.setTest(p, true)
	leave(p)
	advance(1)
	local data, lock = stored(60)
	check(data.currencies.seals == 70 and data.trials.weapon == 2 and lock == nil, "вышел в тестовом режиме: прогресс цел")

	-- кому режим доступен: CreatorId в заглушке 62
	local stranger, owner = join(63), join(62)
	check(stranger.attrs.TestAllowed == nil and owner.attrs.TestAllowed == true, "строку видит только владелец")
	testEvent.OnServerEvent:Fire(stranger, "on")
	check(Profiles.get(stranger).currencies.seals == 0 and resets == 0, "чужой игрок режим не включит, даже напрямую")
	owner.attrs.InHomeBase = true
	testEvent.OnServerEvent:Fire(owner, "on")
	check(Profiles.get(owner).currencies.seals == 0 and resets == 0, "из замка не переключается")
	owner.attrs.InHomeBase = nil
	testEvent.OnServerEvent:Fire(owner, "что-то")
	testEvent.OnServerEvent:Fire(owner, "on")
	check(Profiles.get(owner).currencies.seals == TestMode.SEALS and resets == 1, "владелец включил, замок убран")
	resetOk = false
	testEvent.OnServerEvent:Fire(owner, "off")
	check(Profiles.get(owner).currencies.seals == TestMode.SEALS, "замок строится: режим не меняется")
	resetOk = true
	testEvent.OnServerEvent:Fire(owner, "off")
	check(Profiles.get(owner).currencies.seals == 0, "владелец выключил")
	leave(stranger)
	leave(owner)
	advance(1)

	lockBy(61, nil, 0)
	local busy = join(61)
	advance(120)
	check(Profiles.setTest(busy, true) == false, "на временной копии режим не включается")
	leave(busy)
	advance(1)
end

-- Второй матч закончился, пока итог первого ещё пишется в ящик: дописываются оба (отчёт dot 221)
do
	local release = holdLock(71, 0)
	local p = join(71)
	advance(70)
	local real = memory.UpdateAsync
	memory.UpdateAsync = function(...) -- медленное хранилище
		task.wait(5)
		return real(...)
	end
	finish(p, "first")
	advance(1)
	finish(p, "second")
	advance(20)
	check(#(memory.data["p_71"].inbox or {}) == 2, "в ящике оба итога: " .. #(memory.data["p_71"].inbox or {}))
	memory.UpdateAsync = real
	leave(p)
	advance(1)
	release()
end

-- Закрытие сервера: отключённые им игроки не считаются вышедшими из матча (отчёт dot 221). Последним: сервер закрыт.
do
	local quitter, stayer = join(72), join(73)
	advance(1)
	Profiles.recordMatch(quitter, "left", "bot")
	check(Profiles.get(quitter).stats.left == 1, "обычный выход записан")
	Players.PlayerRemoving:Connect(function(who) -- как BattleServer: ушёл посреди матча
		if who == stayer then
			Profiles.recordMatch(who, "left", "bot")
		end
	end)
	for _, fn in ipairs(closeFns) do
		task.spawn(fn)
	end
	leave(stayer)
	advance(30)
	check(stored(73) and stored(73).stats.left == 0, "закрытие сервера не записало «вышел»")
	check(stored(72).stats.left == 1 and select(2, stored(72)) == nil, "профили записаны, метки сняты")
end

if failed > 0 then
	error("профили на сервере: ошибок " .. failed)
end
print("профили на сервере в порядке")
