-- ModuleScript "PlayerStats" -> ReplicatedStorage.Shared
-- Статистика игрока (З3): что копится в профиле за законченные матчи и что показать на экранах.
-- Считает только сервер (Server.Profiles.finishMatch), клиент лишь читает профиль и рисует.
-- Модуль без обращений к Roblox: его проверяет tests/stats.luau.
--
--   PlayerStats.record(data, result, info) -> цифры этого матча для карточки итога (и какие рекорды побиты)
--   PlayerStats.view(data)                 -> всё для окна «Статистика»: по режимам, по боту, любимые, итоги, рекорды
--   PlayerStats.modeOf(profileMode, perSide, difficulty) -> ключ режима для статистики
--
-- info = { mode, difficulty, race, class, gold, camps, towers, armyLevel, seconds } — всё с сервера матча.

local Schema, Config
if script then
	Schema = require(script.Parent:WaitForChild("ProfileSchema"))
	Config = require(script.Parent:WaitForChild("Config"))
else
	Schema = require("./" .. "ProfileSchema")
	Config = require("./" .. "Config")
end

local PlayerStats = {}

-- Подписи для экранов (порядок строк в окне — как в Schema.STAT_MODES / STAT_BOTS)
PlayerStats.MODE_NAMES = {
	bot = "1 против бота",
	duel = "1 на 1",
	team = "2 на 2",
	teambot = "2 против ботов",
	tutorial = "Учебный матч",
}
PlayerStats.BOT_NAMES = { easy = "Бот: лёгкий", normal = "Бот: средний", hard = "Бот: сложный" }

-- Пределы одного матча: защита от испорченных чисел, а не правило игры
PlayerStats.LIMITS = { gold = 1000000, camps = 500, towers = 16, armyLevel = 99, seconds = 4 * 3600 }
-- Сколько разных рас и классов помнить (больше их в игре нет, это защита профиля от мусора)
PlayerStats.MAX_KEYS = 32

local modeSet, botSet = {}, {}
for _, k in ipairs(Schema.STAT_MODES) do
	modeSet[k] = true
end
for _, k in ipairs(Schema.STAT_BOTS) do
	botSet[k] = true
end

-- Ключ режима для статистики по тому, как прошёл матч: против людей или ботов, сколько героев на стороне
function PlayerStats.modeOf(profileMode, perSide, difficulty)
	if profileMode == "pvp" then
		return (perSide or 1) > 1 and "team" or "duel"
	end
	if difficulty == "tutorial" then
		return "tutorial"
	end
	return (perSide or 1) > 1 and "teambot" or "bot"
end

local function count(v, limit)
	if type(v) ~= "number" or v ~= v or v < 0 then
		return 0
	end
	return math.min(math.floor(v), limit)
end

local function cleanId(v)
	if type(v) ~= "string" or #v == 0 or #v > 32 or not v:match("^[%w_]+$") then
		return nil
	end
	return v
end

local function statsOf(data)
	-- Профиль уже приведён к виду Schema.migrate; здесь только страховка от чужих правок
	local s = data.stats
	for _, key in ipairs({ "byMode", "byBot", "races", "classes", "best" }) do
		if type(s[key]) ~= "table" then
			s[key] = {}
		end
	end
	for _, key in ipairs({ "gold", "camps", "towers" }) do
		if type(s[key]) ~= "number" then
			s[key] = 0
		end
	end
	return s
end

local function line(set, key)
	local l = set[key]
	if type(l) ~= "table" then
		l = { matches = 0, wins = 0, losses = 0, draws = 0 }
		set[key] = l
	end
	return l
end

local function addResult(l, result)
	l.matches = (l.matches or 0) + 1
	if result == "win" then
		l.wins = (l.wins or 0) + 1
	elseif result == "lose" then
		l.losses = (l.losses or 0) + 1
	else
		l.draws = (l.draws or 0) + 1
	end
end

local function bump(map, id)
	if not id then
		return
	end
	if map[id] == nil then
		local n = 0
		for _ in pairs(map) do
			n += 1
		end
		if n >= PlayerStats.MAX_KEYS then
			return
		end
	end
	map[id] = (tonumber(map[id]) or 0) + 1
end

-- Записывает законченный матч (win / lose / draw). Вызывать ровно один раз на матч:
-- MatchRewards.grantMatch уже отсеивает повтор по ключу матча, этот вызов идёт только после него.
-- Возвращает цифры матча для карточки итога: { gold, camps, towers, armyLevel, seconds, result, records = { ключ = true } }.
function PlayerStats.record(data, result, info)
	if result ~= "win" and result ~= "lose" and result ~= "draw" then
		return nil
	end
	info = type(info) == "table" and info or {}
	local s = statsOf(data)
	local L = PlayerStats.LIMITS
	local m = {
		result = result,
		mode = modeSet[info.mode] and info.mode or nil,
		gold = count(info.gold, L.gold),
		camps = count(info.camps, L.camps),
		towers = count(info.towers, L.towers),
		armyLevel = count(info.armyLevel, L.armyLevel),
		seconds = count(info.seconds, L.seconds),
		records = {},
	}
	if m.mode then
		addResult(line(s.byMode, m.mode), result)
		if (m.mode == "bot" or m.mode == "teambot") and botSet[info.difficulty] then
			addResult(line(s.byBot, info.difficulty), result)
			if info.difficulty == "normal" and result == "lose" then
				s.normalLosses = math.min((tonumber(s.normalLosses) or 0) + 1, 1000)
			end
		end
		if result == "win" and m.mode ~= "tutorial" then
			-- Средний не по силам: одной победы над Лёгким мало, нужно несколько (отчёт dot 475). Поражения и ничьи между
			-- ними счёт не сбрасывают, а победа над кем угодно посильнее возвращает Среднего сразу
			local easy = (m.mode == "bot" or m.mode == "teambot") and info.difficulty == "easy"
			local wins = (tonumber(s.easyWins) or 0) + 1
			if easy and PlayerStats.normalTooHard(data, Config.Bot) and wins < Config.Bot.normalAfterEasyWins then
				s.easyWins = wins
			else
				s.normalLosses, s.easyWins = 0, 0
			end
		end
	end
	bump(s.races, cleanId(info.race))
	bump(s.classes, cleanId(info.class))
	s.gold += m.gold
	s.camps += m.camps
	s.towers += m.towers

	-- Рекорды: «новый рекорд» только если прошлый был и его превзошли (первый матч рекордом не считаем).
	-- Учебный матч в рекорды не идёт: бот там поддаётся.
	local best = s.best
	if m.mode ~= "tutorial" then
		for _, key in ipairs({ "armyLevel", "gold", "camps" }) do
			local before = tonumber(best[key]) or 0
			if m[key] > before then
				best[key] = m[key]
				if before > 0 then
					m.records[key] = true
				end
			end
		end
		if result == "win" and m.seconds > 0 then
			local before = tonumber(best.fastestWin) or 0
			if before <= 0 or m.seconds < before then
				best.fastestWin = m.seconds
				if before > 0 then
					m.records.fastestWin = true
				end
			end
		end
	end
	return m
end

-- Самый частый ключ (при равенстве — по алфавиту, чтобы ответ не прыгал)
local function favorite(map)
	local bestId, bestN = nil, 0
	for id, n in pairs(map or {}) do
		n = tonumber(n) or 0
		if n > bestN or (n == bestN and n > 0 and bestId and id < bestId) then
			bestId, bestN = id, n
		end
	end
	return bestId, bestN
end

local function percent(wins, matches)
	if not matches or matches <= 0 then
		return nil
	end
	return math.floor(wins / matches * 100 + 0.5)
end

-- Сколько побед вне учебного боя, во всех режимах вместе
function PlayerStats.realWins(data)
	local byMode = type(data) == "table" and type(data.stats) == "table" and data.stats.byMode
	local n = 0
	for key, l in pairs(type(byMode) == "table" and byMode or {}) do
		if key ~= "tutorial" and type(l) == "table" then
			n += tonumber(l.wins) or 0
		end
	end
	return n
end

-- Проиграл Среднему столько раз подряд, что пора снова предложить Лёгкого. bot — Config.Bot
function PlayerStats.normalTooHard(data, bot)
	local s = type(data) == "table" and type(data.stats) == "table" and data.stats or {}
	return (tonumber(s.normalLosses) or 0) >= bot.easyAfterLosses
end

-- Побед над ботом этой сложности
function PlayerStats.botWins(data, difficulty)
	local s = type(data) == "table" and type(data.stats) == "table" and data.stats or {}
	local l = type(s.byBot) == "table" and s.byBot[difficulty]
	return type(l) == "table" and tonumber(l.wins) or 0
end

-- Предлагать ли сначала Лёгкого бота: побед ещё мало или Средний побеждает раз за разом (отчёты dot 442, 463).
-- bot — Config.Bot
function PlayerStats.wantsEasy(data, bot)
	return PlayerStats.realWins(data) < bot.easyUntilWins or PlayerStats.normalTooHard(data, bot)
end

-- Сколько боёв закончено вне учебного
function PlayerStats.realMatches(data)
	local s = type(data) == "table" and type(data.stats) == "table" and data.stats or {}
	local lessons = type(s.byMode) == "table" and type(s.byMode.tutorial) == "table" and tonumber(s.byMode.tutorial.matches) or 0
	return math.max(0, (tonumber(s.matches) or 0) - lessons)
end

-- Всё для окна «Статистика». Строки режимов с нулём матчей тоже есть (кроме учебного) — видно, что ещё не пробовал.
function PlayerStats.view(data)
	local s = statsOf(data)
	local out = {
		matches = s.matches or 0,
		wins = s.wins or 0,
		losses = s.losses or 0,
		draws = s.draws or 0,
		left = s.left or 0,
		playSeconds = s.playSeconds or 0,
		modes = {},
		bots = {},
		gold = s.gold,
		camps = s.camps,
		towers = s.towers,
		best = {
			armyLevel = tonumber(s.best.armyLevel) or 0,
			fastestWin = tonumber(s.best.fastestWin) or 0,
			gold = tonumber(s.best.gold) or 0,
			camps = tonumber(s.best.camps) or 0,
		},
	}
	out.winRate = percent(out.wins, out.matches)
	for _, key in ipairs(Schema.STAT_MODES) do
		local l = s.byMode[key] or {}
		if key ~= "tutorial" or (l.matches or 0) > 0 then
			table.insert(out.modes, {
				key = key,
				name = PlayerStats.MODE_NAMES[key],
				matches = l.matches or 0,
				wins = l.wins or 0,
				losses = l.losses or 0,
				draws = l.draws or 0,
			})
		end
	end
	for _, key in ipairs(Schema.STAT_BOTS) do
		local l = s.byBot[key] or {}
		table.insert(out.bots, {
			key = key,
			name = PlayerStats.BOT_NAMES[key],
			matches = l.matches or 0,
			wins = l.wins or 0,
			losses = l.losses or 0,
			draws = l.draws or 0,
		})
	end
	out.favoriteRace, out.favoriteRaceMatches = favorite(s.races)
	out.favoriteClass, out.favoriteClassMatches = favorite(s.classes)
	return out
end

-- Время матча для экранов: «12:05» или «1:02:05»
function PlayerStats.clock(seconds)
	seconds = math.max(0, math.floor(tonumber(seconds) or 0))
	local h, mnt, sec = math.floor(seconds / 3600), math.floor(seconds % 3600 / 60), seconds % 60
	if h > 0 then
		return string.format("%d:%02d:%02d", h, mnt, sec)
	end
	return string.format("%d:%02d", mnt, sec)
end

-- Крупное число с пробелами между тысячами: 12 400
function PlayerStats.number(n)
	local s = tostring(math.floor(tonumber(n) or 0))
	local out = s:reverse():gsub("(%d%d%d)", "%1 "):reverse()
	return (out:gsub("^ ", ""))
end

------------------------------------------------------------------
-- Итог матча целиком: статистика и награды (зовёт Profiles.finishMatch, проверяет tests/stats.luau)
------------------------------------------------------------------
PlayerStats.RETRY_MAX = 10 -- сколько матчей с несписанной статистикой ждать повтора

-- Статистика считается на копии и попадает в профиль только целиком. Если запись упала (ошибка в коде),
-- матч ставится в очередь rewards.statsRetry со своим ключом и дописывается при следующем итоге —
-- награды при этом выдаются как обычно, а повтор самих наград по ключу матча не нужен (отчёт dot 81).
local function recordWhole(data, result, info)
	local copy = { stats = Schema.deepCopy(data.stats) }
	local ok, view = pcall(PlayerStats.record, copy, result, info)
	if ok then
		data.stats = copy.stats
	end
	return ok, view
end

local function retryQueue(data)
	local r = data.rewards
	if type(r.statsRetry) ~= "table" then
		r.statsRetry = {}
	end
	return r.statsRetry
end

-- Дописать статистику матчей, которые раньше не записались. Возвращает, сколько дописано.
function PlayerStats.flushRetry(data)
	local queue = retryQueue(data)
	local done, keep = 0, {}
	for _, item in ipairs(queue) do
		if type(item) == "table" and recordWhole(data, item.result, item.info) then
			done += 1
		elseif type(item) == "table" then
			table.insert(keep, item)
		end
	end
	data.rewards.statsRetry = keep
	return done
end

PlayerStats.DEFER_MAX = 10 -- сколько целых итогов, не посчитанных из-за сбоя, ждать повтора

local function deferQueue(data)
	local r = data.rewards
	if type(r.deferred) ~= "table" then
		r.deferred = {}
	end
	return r.deferred
end

-- Один итог матча на профиле work: статистика (или в очередь статистики) и награды по ключу матча.
-- Ошибка в расчёте наград поднимается наружу: вызывающий считает на копии и выбрасывает её.
local function applyResult(work, item, MatchRewards, warnFn)
	local matchView, failed = nil, nil
	if item.result ~= "left" and not MatchRewards.isSeen(work, item.key) then
		local ok, view = recordWhole(work, item.result, item.info)
		if ok then
			matchView = view
		else
			failed = view
		end
	end
	local out = MatchRewards.grantMatch(work, item.result, item.mode, item.now, item.key, item.race, item.tutorial)
	if failed ~= nil and out then
		local queue = retryQueue(work)
		table.insert(queue, { key = item.key, result = item.result, info = Schema.deepCopy(type(item.info) == "table" and item.info or {}) })
		while #queue > PlayerStats.RETRY_MAX do
			local dropped = table.remove(queue, 1)
			if warnFn then
				warnFn("Очередь статистики переполнена, итог матча " .. tostring(dropped and dropped.key) .. " не будет дописан")
			end
		end
		if warnFn then
			warnFn("Статистика матча не записана, повторим со следующим итогом: " .. tostring(failed))
		end
	end
	if out then
		out.match = matchView
	end
	return out
end

-- Итог на отдельной копии: удался — копия становится профилем, нет — профиль прежний.
local function tryApply(work, item, MatchRewards, warnFn)
	local try = Schema.deepCopy(work)
	local ok, out = pcall(applyResult, try, item, MatchRewards, warnFn)
	if ok then
		return true, try, out
	end
	return false, work, out
end

-- Дописать итоги, которые раньше не посчитались из-за сбоя (каждый целиком или снова в очередь).
local function flushDeferred(work, MatchRewards, warnFn)
	local queue = deferQueue(work)
	if #queue == 0 then
		return work
	end
	work.rewards.deferred = {}
	local keep = {}
	for _, item in ipairs(queue) do
		if type(item) == "table" and item.key ~= nil then
			local ok, nextWork = tryApply(work, item, MatchRewards, warnFn)
			if ok then
				work = nextWork
			else
				table.insert(keep, item)
			end
		end
	end
	for _, item in ipairs(keep) do
		table.insert(deferQueue(work), item)
	end
	return work
end

-- Перенос одним разом: та же таблица профиля (на неё ссылается сервер), новое содержимое
local function moveInto(data, work)
	for k in pairs(data) do
		if work[k] == nil then
			data[k] = nil
		end
	end
	for k, v in pairs(work) do
		data[k] = v
	end
end

-- Положить готовый итог { key, result, mode, now, race, tutorial, info } в очередь: посчитает flushPending.
-- Тот же ключ второй раз не кладём.
function PlayerStats.queueResult(data, item)
	local queue = deferQueue(data)
	for _, q in ipairs(queue) do
		if type(q) == "table" and q.key == item.key then
			return
		end
	end
	table.insert(queue, Schema.deepCopy(item))
end

-- Досчитать всё отложенное без нового матча: зовётся при загрузке профиля, чтобы игрок увидел печати,
-- даже если больше не сыграет (отчёт dot 112). Возвращает, сколько целых итогов досчитано.
function PlayerStats.flushPending(data, MatchRewards, warnFn)
	local before = #deferQueue(data)
	if before == 0 and #retryQueue(data) == 0 then
		return 0
	end
	local work = Schema.deepCopy(data)
	PlayerStats.flushRetry(work)
	work = flushDeferred(work, MatchRewards, warnFn)
	moveInto(data, work)
	return before - #deferQueue(data)
end

-- Возвращает итог для карточки (out.match — цифры матча); nil, если матч уже записан; { deferred = true },
-- если расчёт упал (отчёт dot 94): тогда итог целиком ложится в очередь rewards.deferred и считается
-- при следующем итоге или входе игрока (flushPending), а профиль в остальном не меняется.
-- Весь итог считается на копии профиля и переносится в профиль одним разом (отчёт dot 87).
-- Если упадёт только статистика, награды выдаются, а матч ждёт в очереди повтора статистики.
function PlayerStats.finishMatch(data, result, matchMode, now, key, race, tutorial, info, MatchRewards, warnFn)
	local work = Schema.deepCopy(data)
	PlayerStats.flushRetry(work)
	work = flushDeferred(work, MatchRewards, warnFn)
	local item = {
		key = key,
		result = result,
		mode = matchMode,
		now = now,
		race = race,
		tutorial = tutorial,
		info = Schema.deepCopy(type(info) == "table" and info or {}),
	}
	local ok, nextWork, out = tryApply(work, item, MatchRewards, warnFn)
	if ok then
		work = nextWork
	else
		local queue = deferQueue(work)
		local already = false
		for _, q in ipairs(queue) do
			if q.key == key then
				already = true
			end
		end
		if not already then
			table.insert(queue, item)
		end
		while #queue > PlayerStats.DEFER_MAX do
			local dropped = table.remove(queue, 1)
			if warnFn then
				warnFn("Очередь итогов переполнена, итог матча " .. tostring(dropped and dropped.key) .. " не будет посчитан")
			end
		end
		if warnFn then
			warnFn("Итог матча не посчитан, повторим со следующим итогом: " .. tostring(out))
		end
		out = { deferred = true }
	end
	moveInto(data, work)
	return out
end

return PlayerStats
