-- ModuleScript "Army" -> ReplicatedStorage.Shared
-- Казна и уровни армии режима «Главнокомандующий». Чистая логика без Instance:
-- её гоняет tests/army.luau, а сервер вызывает те же функции.
--
-- Состояние армии одной стороны:
--   level      — уровень армии, с 1
--   treasury   — золото в казне
--   picks      — выбранные варианты по уровням: picks[уровень] = номер варианта
--   given      — сколько золота сдал каждый игрок за текущий уровень (решает спор в 2х2)
--   choice     — открытый выбор { level, deadline, votes = { [кто] = номер } } или nil

local Army = {}

function Army.new(Config)
	local A = Config.Army
	local M = {}

	-- heroes — сколько героев у стороны (1 или 2): в «2 на 2» казна наполняется двумя карманами,
	-- поэтому уровни армии дороже (A.teamPrice), иначе матч кончался бы вдвое быстрее
	function M.newState(heroes)
		local mult = (A.teamPrice and A.teamPrice[heroes or 1]) or 1
		return { level = 1, treasury = 0, picks = {}, given = {}, choice = nil, totalIncome = 0, priceMult = mult }
	end

	local function priceOf(st, level)
		local lv = A.levels[level]
		return lv and math.floor(lv.price * (st.priceMult or 1) + 0.5) or nil
	end

	-- Цена следующего уровня или nil, если армия на потолке
	function M.nextPrice(st)
		return priceOf(st, st.level + 1)
	end

	function M.maxLevel()
		local n = 1
		while A.levels[n + 1] do
			n += 1
		end
		return n
	end

	-- Золото в казну. who — игрок (или любой ключ), чтобы в 2х2 знать, кто сколько сдал.
	function M.deposit(st, amount, who)
		if amount <= 0 then
			return
		end
		st.treasury += amount
		st.totalIncome += amount
		if who then
			st.given[who] = (st.given[who] or 0) + amount
		end
	end

	-- Золото с леса: до Config.Army.forest.cap за ход идёт полностью, сверх — с множителем over.
	-- Возвращает, сколько зачислено.
	function M.forestDeposit(st, amount, turn, who)
		local F = A.forest
		if amount <= 0 then
			return 0
		end
		if not F or not F.cap then
			M.deposit(st, amount, who)
			return amount
		end
		if st.forestTurn ~= turn then
			st.forestTurn = turn
			st.forestThisTurn = 0
		end
		local full = math.max(0, math.min(amount, F.cap - st.forestThisTurn))
		local credited = full + (amount - full) * (F.over or 0)
		st.forestThisTurn += amount
		M.deposit(st, credited, who)
		return credited
	end

	-- Сколько ещё золота с леса в этом ходу пойдёт в казну полностью
	function M.forestLeft(st, turn)
		local F = A.forest
		if not F or not F.cap then
			return math.huge
		end
		return math.max(0, F.cap - ((st.forestTurn == turn and st.forestThisTurn) or 0))
	end

	-- Если хватает на следующий уровень, открывает выбор. Возвращает true, если выбор открыт сейчас.
	function M.tryOpenChoice(st, now)
		if st.choice then
			return false
		end
		local price = M.nextPrice(st)
		if price and st.treasury >= price then
			st.choice = { level = st.level + 1, deadline = now + A.choiceTime, votes = {} }
			return true
		end
		return false
	end

	-- level и now необязательны: голос за другой уровень или после срока не принимается
	function M.vote(st, who, index, level, now)
		local c = st.choice
		if not c then
			return false
		end
		if (level ~= nil and level ~= c.level) or (now ~= nil and now > c.deadline) then
			return false
		end
		local opts = A.levels[c.level].options
		if type(index) ~= "number" or not opts[index] then
			return false
		end
		c.votes[who] = index
		return true
	end

	-- Какой вариант побеждает: если все выбрали одно — оно; если разное — того, кто сдал больше
	-- за этот уровень; если никто не выбрал — первый.
	-- voters (необязательно) — кто сейчас решает: голос вышедшего напарника не считается (отчёт dot 63).
	-- Голос бота ("bot") считается всегда. Пустой список — решает бот, а если его голоса нет, первый вариант
	-- (оба человека ушли: их старые голоса не в счёт, отчёт dot 72).
	function M.winningOption(st, voters)
		local c = st.choice
		local allowed = nil
		if voters then
			allowed = { bot = true }
			for _, v in ipairs(voters) do
				allowed[v] = true
			end
		end
		local best, bestGiven = nil, -1
		for who, idx in pairs(c.votes) do
			local g = st.given[who] or 0
			if allowed and not allowed[who] then
				continue
			end
			if g > bestGiven or (g == bestGiven and idx < best) then
				best, bestGiven = idx, g
			end
		end
		return best or 1
	end

	-- Закрывает выбор, если проголосовали все voters или вышло время.
	-- voters — список тех, кто должен выбрать (пустой — выбор бота, решается сразу через vote).
	-- Возвращает номер выбранного варианта или nil, если выбор ещё открыт.
	function M.resolve(st, now, voters)
		local c = st.choice
		if not c then
			return nil
		end
		local all = true
		for _, v in ipairs(voters or {}) do
			if c.votes[v] == nil then
				all = false
			end
		end
		if not all and now < c.deadline then
			return nil
		end
		local idx = M.winningOption(st, voters)
		local price = priceOf(st, c.level)
		st.treasury -= price
		st.level = c.level
		st.picks[c.level] = idx
		st.given = {}
		st.choice = nil
		return idx
	end

	-- Сила армии: +perLevel за каждый уровень после первого и бонусы выбранных вариантов
	function M.multiplier(st)
		local m = 1 + A.perLevel * (st.level - 1)
		for lv, idx in pairs(st.picks) do
			local opt = A.levels[lv].options[idx]
			if opt.bonus then
				m += opt.bonus
			end
		end
		return m
	end

	-- Во сколько раз армия этого уровня бьёт по постройкам сильнее (Config.Army.siegeByLevel)
	function M.siegeMult(st)
		local t = A.siegeByLevel
		return t and (t[st.level] or t[#t]) or 1
	end

	-- Сколько ходов длится матч: предел или страховка
	function M.lastTurn()
		return A.turns or A.turnCap or 30
	end

	-- Выбранные варианты по порядку уровней
	local function pickedOptions(st)
		local list = {}
		for lv = 2, st.level do
			local idx = st.picks[lv]
			if idx then
				table.insert(list, A.levels[lv].options[idx])
			end
		end
		return list
	end

	-- Состав волны номер waveIndex (счёт с 1 за весь матч): список { class, rank, lane, banner }
	function M.wave(st, waveIndex)
		local opts = pickedOptions(st)
		local veterans = false
		for _, o in ipairs(opts) do
			if o.veterans then
				veterans = true
			end
		end
		local perLane = {}
		for _, u in ipairs(A.start) do
			table.insert(perLane, { class = u.class, rank = u.rank })
		end
		local rotating = {}
		for _, o in ipairs(opts) do
			if o.add then
				if o.add.rotate then
					table.insert(rotating, o.add)
				else
					table.insert(perLane, { class = o.add.class, rank = o.add.rank, banner = o.add.banner })
				end
			end
		end
		local out = {}
		for lane = 1, 3 do
			for _, u in ipairs(perLane) do
				local rank = u.rank
				if veterans and rank == 1 then
					rank = 2
				end
				table.insert(out, { class = u.class, rank = rank, lane = lane, banner = u.banner or nil })
			end
		end
		-- Особые бойцы (легенда): один на волну, линии по очереди
		for k, u in ipairs(rotating) do
			local lane = (waveIndex + k - 2) % 3 + 1
			table.insert(out, { class = u.class, rank = u.rank, lane = lane })
		end
		return out
	end

	-- Сколько волн в ходу turn
	function M.wavesIn(turn)
		return turn == 1 and A.wavesFirst or A.wavesPerTurn
	end

	-- Описание вариантов открытого выбора для интерфейса
	function M.choiceInfo(st, now)
		local c = st.choice
		if not c then
			return nil
		end
		local opts = {}
		for i, o in ipairs(A.levels[c.level].options) do
			opts[i] = { name = o.name, note = o.note }
		end
		return { level = c.level, timeLeft = math.max(0, c.deadline - now), options = opts }
	end

	-- Бот выбирает сам: чуть чаще первый вариант
	function M.botPick(st, rng)
		local r = rng and rng() or math.random()
		return r < 0.55 and 1 or 2
	end

	return M
end

return Army
