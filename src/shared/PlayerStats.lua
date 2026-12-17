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

local Schema
if script then
	Schema = require(script.Parent:WaitForChild("ProfileSchema"))
else
	Schema = require("./" .. "ProfileSchema")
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

return PlayerStats
