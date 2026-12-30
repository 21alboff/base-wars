-- ModuleScript "Army" -> ReplicatedStorage.Shared
-- Казна и уровни армии режима «Главнокомандующий». Чистая логика без Instance:
-- её гоняет tests/army.luau, а сервер вызывает те же функции.
--
-- Состояние армии одной стороны:
--   level      — уровень армии, с 1
--   treasury   — золото в казне
--   picks      — выбранные варианты по уровням: picks[уровень] = номер варианта
--   given      — сколько золота сдал каждый игрок за текущий уровень (решает спор в 2х2). У игроков по UserId:
--                вышел и вернулся в тот же матч — вклад цел (отчёт dot 238). Читать через givenBy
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
	local function idOf(who)
		return type(who) ~= "string" and who.UserId or who
	end
	function M.givenBy(st, who)
		return st.given[idOf(who)] or 0
	end

	function M.deposit(st, amount, who)
		if amount <= 0 then
			return
		end
		st.treasury += amount
		st.totalIncome += amount
		if who then
			st.given[idOf(who)] = M.givenBy(st, who) + amount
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

	-- Бот с настройками def (Config.Bot.levels) ушёл вперёд соперника enemy, насколько ему можно: новый уровень
	-- армии пока не берёт, казна копится
	function M.tooFarAhead(def, st, enemy)
		if not (def and def.maxLead) then
			return false
		end
		local lead = def.maxLead
		if def.noLeadBehind and enemy.totalIncome < st.totalIncome then
			lead = 0
		end
		return st.level >= enemy.level + lead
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

	-- Никто не выбрал: растёт самая слабая шкала, при равенстве — карточка левее. Раньше брали всегда левую, и молчащий
	-- новичок все уровни получал один урон по врагам: 9 побед из 40 над Лёгким ботом против 18 (отчёт dot 331).
	function M.weakest(st, level)
		local points, best = M.scales(st), 1
		local opts = A.levels[level].options
		for i, o in ipairs(opts) do
			if points[o.scale] < points[opts[best].scale] then
				best = i
			end
		end
		return best
	end

	-- Какой вариант побеждает: если все выбрали одно — оно; если разное — того, кто сдал больше
	-- за этот уровень; если никто не выбрал — M.weakest.
	-- voters (необязательно) — кто сейчас решает: голос вышедшего напарника не считается (отчёт dot 63).
	-- Голос бота ("bot") считается всегда. Пустой список — решает бот, а если его голоса нет, M.weakest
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
			local g = M.givenBy(st, who)
			if allowed and not allowed[who] then
				continue
			end
			if g > bestGiven or (g == bestGiven and idx < best) then
				best, bestGiven = idx, g
			end
		end
		return best or M.weakest(st, c.level)
	end

	-- Голоса voters разошлись? Возвращает { who — чей голос победил (nil — вклад равный, взят меньший номер),
	-- given — сколько он сдал, other — сколько сдал другой } или nil, если спора нет. Звать до resolve: он обнуляет вклад.
	function M.dispute(st, voters)
		local c = st.choice
		local a, b = voters[1], voters[2]
		if not c or not a or not b or not c.votes[a] or not c.votes[b] or c.votes[a] == c.votes[b] then
			return nil
		end
		local ga, gb = M.givenBy(st, a), M.givenBy(st, b)
		if gb > ga then
			a, ga, gb = b, gb, ga
		end
		return { who = ga > gb and a or nil, given = ga, other = gb }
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

	-- Сила армии: +perLevel за каждый уровень после первого. Очки решений — отдельно, см. M.scales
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

	-- Шкалы армии: очки урона по врагам (damage), урона по зданиям (building) и прочности (armor).
	-- С каждым решением растёт одна из них. Что дают очки в бою, считает BattleSim (Config.Army.scales).
	function M.scales(st)
		local r = { damage = 0, building = 0, armor = 0 }
		for lv = 2, st.level do
			local o = st.picks[lv] and A.levels[lv].options[st.picks[lv]]
			if o then
				r[o.scale] += 1
			end
		end
		return r
	end

	-- Облик бойца на уровне армии level: 1 — обычный, 2 — тяжёлый, 3 — гигант (Config.Army.looks). Только вид.
	function M.look(class, rank, level)
		local t = A.looks and A.looks[class]
		local look = t and (t[level] or t[#t]) or 1
		return rank < A.giantRank and math.min(look, 2) or look
	end

	-- Состав волны номер waveIndex (счёт с 1 за весь матч): список { class, rank, lane, look, fresh }.
	-- fresh — боец последнего решения (в бою его подпись золотая)
	function M.wave(st, waveIndex)
		local perLane, rotating = {}, {}
		for _, u in ipairs(A.start) do
			table.insert(perLane, u)
		end
		for lv = 2, st.level do
			local o = st.picks[lv] and A.levels[lv].options[st.picks[lv]]
			for _, u in ipairs({ A.levels[lv].grow or false, o and o.add or false }) do
				if u then
					table.insert(u.rotate and rotating or perLane, { class = u.class, rank = u.rank, fresh = lv == st.level and o ~= nil and u == o.add or nil })
				end
			end
		end
		local out = {}
		for lane = 1, 3 do
			for _, u in ipairs(perLane) do
				table.insert(out, { class = u.class, rank = u.rank, lane = lane, look = M.look(u.class, u.rank, st.level), fresh = u.fresh })
			end
		end
		-- Особые бойцы (легенда): один на волну, линии по очереди
		for k, u in ipairs(rotating) do
			table.insert(out, { class = u.class, rank = u.rank, lane = (waveIndex + k - 2) % 3 + 1,
				look = M.look(u.class, u.rank, st.level), fresh = u.fresh })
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
