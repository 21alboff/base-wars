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
	-- waveIndex — номер последней вышедшей волны: от него считаются временные подкрепления (rush).
	-- Возвращает номер выбранного варианта или nil, если выбор ещё открыт.
	function M.resolve(st, now, voters, waveIndex)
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
		st.since = st.since or {}
		st.since[c.level] = waveIndex or 0
		st.given = {}
		st.choice = nil
		return idx
	end

	-- Сила армии: +perLevel за каждый уровень после первого. Прибавки решений считаются по бойцам, см. M.wave
	function M.multiplier(st)
		return 1 + A.perLevel * (st.level - 1)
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

	-- Временное подкрепление (rush) решения уровня lv ещё выходит в волне waveIndex?
	function M.rushLeft(st, lv, waveIndex)
		local idx = st.picks[lv]
		local rush = idx and A.levels[lv].options[idx].rush
		local since = st.since and st.since[lv]
		if not rush or not since or waveIndex <= since then
			return 0
		end
		return math.max(0, since + rush.waves - waveIndex + 1)
	end

	-- Состав волны номер waveIndex (счёт с 1 за весь матч): список { class, rank, lane, banner, fresh, hp, dmg, building }.
	-- fresh — боец последнего решения (в бою его подпись золотая), hp, dmg и building — множители решений
	function M.wave(st, waveIndex)
		local perLane, rotating = {}, {}
		for _, u in ipairs(A.start) do
			table.insert(perLane, { class = u.class, rank = u.rank })
		end
		local army = { hp = 1, dmg = 1, building = 1 }
		local ups, last = {}, nil
		local function join(list, lv)
			for _, u in ipairs(list or {}) do
				for _ = 1, u.count or 1 do
					table.insert(u.rotate and rotating or perLane, { class = u.class, rank = u.rank or 1, banner = u.banner, level = lv })
				end
			end
		end
		for lv = 2, st.level do
			local o = st.picks[lv] and A.levels[lv].options[st.picks[lv]]
			if o then
				join(o.add, lv)
				if M.rushLeft(st, lv, waveIndex) > 0 then
					join(o.rush.add, lv)
				end
				if o.up then
					local up = ups[o.up.class] or { hp = 1, dmg = 1 }
					up.hp += o.up.hp or 0
					up.dmg += o.up.dmg or 0
					ups[o.up.class] = up
				end
				for k, v in pairs(o.army or {}) do
					army[k] += v
				end
				last = lv == st.level and o or nil
			end
		end
		local out = {}
		local function put(u, lane)
			local up = ups[u.class]
			table.insert(out, {
				class = u.class, rank = u.rank, lane = lane, banner = u.banner,
				fresh = u.level == st.level or (last ~= nil and last.up ~= nil and last.up.class == u.class) or nil,
				hp = army.hp * (up and up.hp or 1), dmg = army.dmg * (up and up.dmg or 1), building = army.building,
			})
		end
		for lane = 1, 3 do
			for _, u in ipairs(perLane) do
				put(u, lane)
			end
		end
		-- Особые бойцы (легенда): один на волну, линии по очереди
		for k, u in ipairs(rotating) do
			put(u, (waveIndex + k - 2) % 3 + 1)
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
			opts[i] = { name = o.name }
		end
		return { level = c.level, timeLeft = math.max(0, c.deadline - now), options = opts }
	end

	-- Бот выбирает сам, наугад
	function M.botPick(st, rng)
		local n = st.choice and #A.levels[st.choice.level].options or 3
		return math.min(n, math.floor((rng and rng() or math.random()) * n) + 1)
	end

	return M
end

return Army
