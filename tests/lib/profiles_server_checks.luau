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

if failed > 0 then
	error("профили на сервере: ошибок " .. failed)
end
print("профили на сервере в порядке")
