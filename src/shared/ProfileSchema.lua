-- ModuleScript "ProfileSchema" -> ReplicatedStorage.Shared
-- Что хранится в профиле игрока между заходами, значения по умолчанию и перевод старых профилей на новый вид.
-- Модуль без обращений к Roblox: его же проверяет tests/profile.luau.
--
-- Правила для всех, кто добавляет сюда поля:
--   * ключи таблиц только строки (DataStore хранит JSON, числовые ключи вперемешку со строками ломаются);
--   * новое поле достаточно добавить в Defaults: у старых профилей оно появится само при загрузке;
--   * переименование или перенос поля: поднять VERSION и дописать шаг в Migrations, старые данные не терять.

local Schema = {}

Schema.VERSION = 8

-- Валюта одна: печати. Сила в матчах не продаётся: оружие и бусты из лавки (Shared.Economy) работают только на Арене.
Schema.Currencies = {
	seals = { name = "Печати", max = 10000000 }, -- за матчи; немного за Арену и обмен монет замков; тратятся в лавке гоблина
	marks = { name = "Знаки испытаний", max = 10000000 }, -- больше не выдаются: версия 2 обменяла их на печати 1 к 1
}

-- Виды открываемых обликов. Внутри каждого вида набор id -> true.
Schema.UnlockKinds = {
	unitSkins = true, -- облики бойцов: "<раса>.<класс>.<вариант>", например "Kingdom.Cavalry.gold"
	banners = true, -- знамёна
	citadelSkins = true, -- облики Цитадели: "<раса>.<вариант>"
	heroSkins = true, -- облики героя
	buildingSkins = true, -- облики построек своей базы: "<раса>.<постройка>.<вариант>"
	bundles = true, -- купленные за Robux наборы навсегда ("heraldry", "stoneyard")
	-- путь наград между матчами (Shared.MatchRewards), только украшения:
	badges = true, -- нашивки профиля
	emotes = true, -- жесты героя
	swords = true, -- облики меча героя
	frames = true, -- рамки профиля
}

-- Настройки, которые игрок меняет сам. Клиент присылает только их, и каждое значение проверяется здесь.
Schema.Settings = {
	music = { kind = "number", min = 0, max = 1, default = 0.6 },
	sfx = { kind = "number", min = 0, max = 1, default = 0.8 },
	graphics = { kind = "choice", options = { auto = true, light = true, full = true }, default = "auto" }, -- графика: client LiteMode
	cameraShake = { kind = "boolean", default = true },
	showDamage = { kind = "boolean", default = true },
}

-- Сколько последних покупок за Robux помнить, чтобы не выдать одну покупку дважды
Schema.MAX_RECEIPTS = 100
-- Сколько бойцов может жить на своей базе одновременно
Schema.MAX_RESIDENTS = 12

-- Режимы и сложности бота, по которым ведётся статистика (З3). Ключи — id из Shared.Modes и Config.Bot.order;
-- "tutorial" — учебный матч против бота.
Schema.STAT_MODES = { "bot", "duel", "team", "teambot", "tutorial" }
Schema.STAT_BOTS = { "easy", "normal", "hard" }

local function statLines(keys)
	local t = {}
	for _, key in ipairs(keys) do
		t[key] = { matches = 0, wins = 0, losses = 0, draws = 0 }
	end
	return t
end

local function settingsDefaults()
	local t = {}
	for key, rule in pairs(Schema.Settings) do
		t[key] = rule.default
	end
	return t
end

-- Пустой профиль нового игрока
function Schema.defaults()
	local unlocks = {}
	for kind in pairs(Schema.UnlockKinds) do
		unlocks[kind] = {}
	end
	local currencies = {}
	for id in pairs(Schema.Currencies) do
		currencies[id] = 0
	end
	return {
		version = Schema.VERSION,
		currencies = currencies,
		unlocks = unlocks,
		-- Что надето сейчас. Пусто = облик по умолчанию.
		equipped = {
			banner = nil,
			heroSkin = nil,
			citadel = {}, -- раса -> облик Цитадели
			units = {}, -- раса -> { класс -> облик бойца }
		},
		-- Своя база вне боя (В2)
		base = {
			race = nil, -- чей замок стоит на базе; пусто = последняя выбранная раса
			residents = {}, -- кто из бойцов живёт на базе: список "<раса>.<класс>"
			buildings = {}, -- id варианта -> true: какие дополнительные облики зданий стоят (Shared.BuildingLooks)
			built = {}, -- "<раса>.<здание>" -> true: построенные здания (Shared.HomeWorlds, поле plots)
			owned = {}, -- раса -> true: открытые базы, кроме Королевства (оно открыто всегда)
			castles = {}, -- раса -> казна её замка: монеты и доход зданий, считает Shared.Economy
			finished = {}, -- раса -> true: в замке построено всё, это даёт скидку в других
			exchange = { day = 0, seals = 0 }, -- сколько печатей сегодня получено обменом монет
			-- раса -> квест её базы: "free" (базой владели до квестов, вход открыт) | "sail" | "signed" | "sawmill" | "quarry" |
			-- "done" (Shared.HomeQuest). Пусто: квест ещё у гоблина на площади, база закрыта
			quests = {},
			open = false, -- замок открыт без квеста: игроки, которые были до его появления
			visitors = "friends", -- кто может зайти в гости: "friends" | "all" | "nobody"
		},
		-- Арена гладиаторов (В3)
		trials = {
			weapon = 1, -- уровень оружия Арены: такой зал им можно пройти (Shared.TrialRules)
			weaponWork = 0, -- сколько урона по манекену уже засчитано до следующего уровня
			weaponXp = 0, -- прежняя прокачка в ударах, всегда 0: её читают только серверы со старой сборкой
			look = 0, -- выбранный в оружейной вид: номер открытого оружия; 0 — вид своего уровня
			power2 = false, -- куплена сила ×2
			dummy = 1, -- ступень манекена (TrialRules.DummyMults)
			stones = 0, -- точильных камней в запасе
			stoneUntil = 0, -- до какого времени (os.time) действует камень
			elixirs = 0, -- эликсиров в запасе
			day = 0, -- день (UTC) счётчиков ниже
			daySeals = 0, -- печати за повторные победы сегодня
			reached = 1, -- самый дальний открытый уровень
			best = {}, -- уровень (строкой) -> лучшее время победы в секундах
		},
		-- Лавка гоблина (Shared.Economy)
		shop = {
			owned = {}, -- постоянные покупки: "sawmill2", "quarry2" -> true
			storage = 1, -- уровень склада базы
			deal = { day = 0, id = "", key = "" }, -- предложение дня
		},
		-- Счётчики для наград дня и недели (Ж1)
		rewards = {
			day = 0, -- номер дня (UTC), к которому относятся счётчики дня
			firstMatchToday = false, -- награда за первый матч дня уже выдана
			week = 0, -- номер недели (UTC, с понедельника)
			weekMatches = 0,
			weekClaimed = {}, -- "3" / "6" -> true: награда за 3 и 6 матчей недели выдана
			track = {}, -- id награды пути (MatchRewards.Track) -> true: уже получена
			seen = {}, -- ключи последних записанных матчей: итог одного матча не начисляется дважды
			tutorialPaid = false, -- печати за первое прохождение обучения выданы
			statsRetry = {}, -- матчи, чья статистика не записалась: { key, result, info }, дописываются позже
			deferred = {}, -- целые итоги, не посчитанные из-за сбоя: считаются при следующем итоге или входе (PlayerStats)
		},
		stats = {
			matches = 0,
			wins = 0,
			losses = 0,
			draws = 0,
			botMatches = 0,
			pvpMatches = 0,
			left = 0, -- вышел из матча до конца
			playSeconds = 0,
			-- Статистика игрока (З3, Shared.PlayerStats): по режимам, по сложности бота, расы и классы,
			-- сколько всего сделано и лучшее за один матч. Всё считает сервер в конце матча.
			byMode = statLines(Schema.STAT_MODES), -- режим -> { matches, wins, losses, draws }
			byBot = statLines(Schema.STAT_BOTS), -- сложность бота -> { matches, wins, losses, draws }
			normalLosses = 0, -- поражений от Среднего бота; когда обнуляется, решает PlayerStats.record
			easyWins = 0, -- побед над Лёгким с тех пор, как Средний оказался не по силам
			races = {}, -- раса -> законченных матчей ею
			classes = {}, -- класс героя -> законченных матчей им
			gold = 0, -- золота сдано в казну за все матчи
			camps = 0, -- лагерей зачищено (с долей в награде)
			towers = 0, -- вражеских башен снесено стороной игрока
			best = {
				armyLevel = 0, -- лучший уровень армии к концу матча
				fastestWin = 0, -- самая быстрая победа в секундах; 0 = побед ещё не было
				gold = 0, -- больше всего золота в казну за один матч
				camps = 0, -- больше всего лагерей за один матч
			},
		},
		lastRace = nil,
		lastClass = nil, -- класс героя, который игрок выбрал сам в последний раз; пусто = ещё не выбирал
		tutorial = { done = false, step = 0 },
		introSeen = false, -- полная заставка начала матча уже показана (Server.MatchIntro)
		settings = settingsDefaults(),
		purchases = { receipts = {} }, -- последние PurchaseId, уже выданные (Ж3)
		meta = { created = 0, lastJoin = 0, joins = 0 },
	}
end

function Schema.deepCopy(value)
	if type(value) ~= "table" then
		return value
	end
	local t = {}
	for k, v in pairs(value) do
		t[k] = Schema.deepCopy(v)
	end
	return t
end

-- Дописывает в data всё, чего в нём нет по сравнению с образцом. Лишние ключи не трогает:
-- их мог записать более новый сервер, и они не должны пропасть.
local function reconcile(data, template)
	for k, v in pairs(template) do
		local cur = data[k]
		if cur == nil then
			data[k] = Schema.deepCopy(v)
		elseif type(v) == "table" and type(cur) == "table" then
			reconcile(cur, v)
		elseif type(v) ~= type(cur) and v ~= nil then
			-- Тип поля поменялся или данные испорчены: берём значение по умолчанию
			data[k] = Schema.deepCopy(v)
		end
	end
end

-- Шаги перевода: Migrations[n] переводит профиль версии n в версию n + 1
Schema.Migrations = {}

-- 1 -> 2: палка с силой 1–30 стала оружием с уровнем 1–10, Знаки испытаний обменяны на печати,
-- базы рас стали платными. Всё, чем игрок уже пользовался, остаётся у него.
local OLD_STICK = { 1, 2, 3, 5, 7, 9 } -- какая сила палки раньше требовалась в залах 1–6
Schema.Migrations[1] = function(data)
	local t = type(data.trials) == "table" and data.trials or {}
	data.trials = t
	if t.weapon == nil then
		local stick = tonumber(t.stickLevel) or 1
		t.weapon = 1
		for hall, need in ipairs(OLD_STICK) do
			if stick >= need then
				t.weapon = hall
			end
		end
	end
	t.stickLevel, t.stickXp = nil, nil
	-- шестой зал был последним: кто его прошёл, тому открыт седьмой
	if type(t.best) == "table" and t.best["6"] ~= nil and t.reached == 6 then
		t.reached = 7
	end

	local c = type(data.currencies) == "table" and data.currencies or {}
	data.currencies = c
	local marks = tonumber(c.marks) or 0
	if marks > 0 then
		c.seals = math.min((tonumber(c.seals) or 0) + math.floor(marks), Schema.Currencies.seals.max)
	end
	c.marks = 0

	local base = type(data.base) == "table" and data.base or {}
	data.base = base
	base.owned = type(base.owned) == "table" and base.owned or {}
	local function keep(race)
		if type(race) == "string" and race ~= "" then
			base.owned[race] = true
		end
	end
	keep(base.race)
	keep(data.lastRace)
	if type(base.built) == "table" then
		for key in pairs(base.built) do
			keep(string.match(tostring(key), "^(%w+)%."))
		end
	end
	return data
end

-- 2 -> 3: прокачка оружия считается уроном по манекену, а не ударами. Уровень остаётся, начатая полоска остаётся на той же доле.
-- Предложение дня могло стоять на уровне оружия или манекене старого вида: такое выбирается заново.
local OLD_NEED = { 540, 1440, 2700, 4500, 7200, 10800, 16200, 23400, 32400 }
local NEW_NEED = { 5000, 17000, 42000, 100000, 200000, 420000, 850000, 1600000, 3000000 }
Schema.Migrations[2] = function(data)
	local t = type(data.trials) == "table" and data.trials or {}
	data.trials = t
	local level, xp = tonumber(t.weapon) or 1, tonumber(t.weaponXp) or 0
	local old = OLD_NEED[level]
	t.weaponXp = old and xp > 0 and math.floor(math.min(xp / old, 0.999) * NEW_NEED[level]) or 0
	t.dayXp = nil
	local deal = type(data.shop) == "table" and data.shop.deal
	if type(deal) == "table" and (deal.id == "weapon" or deal.id == "dummy") then
		data.shop.deal = nil
	end
	return data
end

-- 3 -> 4: урон переехал в своё поле. Сервер со старой сборкой считает weaponXp ударами и за накопленный урон
-- выдал бы лишние уровни, а теперь прочтёт там ноль.
Schema.Migrations[3] = function(data)
	local t = type(data.trials) == "table" and data.trials or {}
	data.trials = t
	t.weaponWork = tonumber(t.weaponXp) or 0
	t.weaponXp = 0
	return data
end

-- 4 -> 5: после тролля встали три новые арки, робот, минотавр и ходячий город (VII–IX), прежние VII–X стали X–XIII.
-- Рекорды переезжают вместе с боссами, всё открытое остаётся открытым.
Schema.Migrations[4] = function(data)
	local t = type(data.trials) == "table" and data.trials or {}
	data.trials = t
	if type(t.best) == "table" then
		for hall = 10, 7, -1 do
			t.best[tostring(hall + 3)], t.best[tostring(hall)] = t.best[tostring(hall)], nil
		end
	end
	local reached = tonumber(t.reached)
	if reached and reached >= 8 then
		t.reached = reached + 3
	end
	return data
end

-- 5 -> 6: вторым боссом Арены стал могильщик, пара волков ушла в арку III на место кабана. Рекорд волков переезжает вместе
-- с ними, рекорд кабана уходит, у могильщика рекорда ещё нет. Всё открытое остаётся открытым.
Schema.Migrations[5] = function(data)
	local t = type(data.trials) == "table" and data.trials or {}
	data.trials = t
	if type(t.best) == "table" then
		t.best["3"], t.best["2"] = t.best["2"], nil
	end
	return data
end

-- 6 -> 7: после минотавра девятой аркой встал паладин тьмы, прежние IX–XIII стали X–XIV. Рекорды переезжают вместе с
-- боссами. Кому был открыт ходячий город, тому он открыт и в арке X.
Schema.Migrations[6] = function(data)
	local t = type(data.trials) == "table" and data.trials or {}
	data.trials = t
	if type(t.best) == "table" then
		for hall = 13, 9, -1 do
			t.best[tostring(hall + 1)], t.best[tostring(hall)] = t.best[tostring(hall)], nil
		end
	end
	local reached = tonumber(t.reached)
	if reached and reached >= 9 then
		t.reached = reached + 1
	end
	return data
end

-- 7 -> 8: в третьей арке вместо пары волков труппа, в четвёртой вместо вожака со стаей йети (решение ilias 28.12.2026).
-- Время победы над волками не рекорд новых боссов: оно стирается. Открытые арки остаются открытыми.
local cleanArena -- ниже
Schema.Migrations[7] = function(data)
	local t = type(data.trials) == "table" and data.trials or {}
	data.trials = t
	if type(t.best) == "table" then
		cleanArena(t) -- испорченный номер арки восстановить, пока рекорды 3 и 4 ещё целы (отчёт dot 438)
		t.best["3"], t.best["4"] = nil, nil
	end
	return data
end

-- Уровень оружия, ступень манекена и вид — целые числа. Испорченное значение приводим к целому, а не теряем:
-- по дробной ступени не находится множитель манекена.
-- Верхние границы (как в TrialRules, это проверяет tests/profile.luau) не трогают профиль более новой версии игры.
Schema.MAX_WEAPON, Schema.MAX_DUMMY = 10, 6
Schema.MAX_ARENA = 14 -- арок на Арене

-- Рекорды и дальняя открытая арка (отчёт dot 310): строка вместо времени роняла табличку и выдачу награды.
-- Негодный рекорд убираем. Негодный номер арки восстанавливаем по самому дальнему рекорду.
-- Рекорды профиля более новой версии не трогаем вовсе: там они могут храниться иначе.
function cleanArena(t, newer)
	local farthest = 0
	if not newer and type(t.best) == "table" then
		local best = {}
		for key, value in pairs(t.best) do
			local hall, seconds = tonumber(key), tonumber(value)
			if hall and hall % 1 == 0 and hall >= 1 and hall <= Schema.MAX_ARENA and seconds and seconds >= 0 and seconds < math.huge then
				best[tostring(hall)] = seconds
				farthest = math.max(farthest, hall)
			end
		end
		t.best = best
	end
	-- победил босса — следующая арка открыта, даже если номер сохранился меньше (отчёт dot 321)
	local opened = newer and 1 or math.min(farthest + 1, Schema.MAX_ARENA)
	local reached = tonumber(t.reached)
	if reached and reached >= 1 and reached < math.huge and (newer or reached <= Schema.MAX_ARENA) then
		t.reached = math.max(math.floor(reached), opened)
	else
		t.reached = opened
	end
end

local function cleanTrials(t, newer)
	for key, least in pairs({ weapon = 1, dummy = 1, look = 0 }) do
		local n = tonumber(t[key])
		if n and n == n and math.abs(n) < math.huge then
			t[key] = math.max(least, math.floor(n))
		else
			t[key] = nil -- значение по умолчанию допишет reconcile
		end
	end
	if not newer then
		t.weapon = t.weapon and math.min(t.weapon, Schema.MAX_WEAPON)
		t.dummy = t.dummy and math.min(t.dummy, Schema.MAX_DUMMY)
		t.look = t.look and math.min(t.look, t.weapon or 1)
	end
	local work = tonumber(t.weaponWork)
	t.weaponWork = work and work >= 0 and work < math.huge and work or nil
	cleanArena(t, newer)
end

-- Квесты баз из прежних полей base.quest (один на все базы) и base.open (играл до появления квеста)
function Schema.baseQuests(data)
	local base, out = data.base, {}
	local quest, castles = base.quest, type(base.castles) == "table" and base.castles or {}
	local owned = { Kingdom = true }
	for race in pairs(type(base.owned) == "table" and base.owned or {}) do
		owned[race] = true
	end
	if quest == nil or base.open == true then
		for race in pairs(owned) do
			out[race] = "free"
		end
	end
	if type(quest) == "string" and quest ~= "" then
		if quest == "done" then
			for race, c in pairs(castles) do -- на второй базе здания заводились сами, квеста там не было
				if type(c) == "table" and c.sawmill and c.quarry then
					out[race] = "done"
				end
			end
		end
		out[owned[base.race] and base.race or "Kingdom"] = quest
	end
	return out
end

-- Профиль записан более новой версией игры, а этот сервер старый. Номера арок в нём могли сдвинуться, поэтому победы на
-- Арене на таком сервере не записываем: рекорд достался бы другому боссу, а печати выдались бы дважды (отчёт dot 310).
function Schema.isNewer(data)
	return type(data) == "table" and (tonumber(data.version) or 0) > Schema.VERSION
end

-- Номера арок в рекордах — строки. Числовой ключ при сдвиге арок остался бы на старом месте, и рекорд достался бы
-- другому боссу (отчёт dot 334). Если есть оба ключа, берём лучшее время.
local function stringHalls(best)
	for key, value in pairs(table.clone(best)) do
		if type(key) == "number" then
			local name = string.format("%.14g", key)
			local old, new = tonumber(best[name]), tonumber(value)
			best[key] = nil
			best[name] = old and new and math.min(old, new) or old or value
		end
	end
end

-- Приводит сохранённые данные к текущему виду. Возвращает таблицу (ту же или новую).
function Schema.migrate(data)
	if type(data) ~= "table" then
		return Schema.defaults()
	end
	if not Schema.isNewer(data) and type(data.trials) == "table" and type(data.trials.best) == "table" then
		stringHalls(data.trials.best)
	end
	local v = tonumber(data.version) or 1
	while v < Schema.VERSION do
		local step = Schema.Migrations[v]
		if step then
			data = step(data) or data
		end
		v += 1
	end
	-- Профиль от более новой версии игры не понижаем: только дописываем недостающее
	data.version = math.max(tonumber(data.version) or 0, Schema.VERSION)
	-- Квест сначала был один на игрока, теперь у каждой базы свой
	if type(data.base) ~= "table" then
		data.base = {}
	end
	if type(data.base.quests) ~= "table" then
		data.base.quests = Schema.baseQuests(data)
		data.base.quest, data.base.open = nil, nil
	end
	if type(data.trials) == "table" then
		cleanTrials(data.trials, Schema.isNewer(data))
	end
	reconcile(data, Schema.defaults())
	return data
end

-- Проверяет значение настройки от клиента. Возвращает годное значение или nil.
function Schema.cleanSetting(key, value)
	local rule = Schema.Settings[key]
	if not rule then
		return nil
	end
	if rule.kind == "boolean" then
		if type(value) == "boolean" then
			return value
		end
		return nil
	end
	if rule.kind == "choice" then
		if type(value) == "string" and rule.options[value] then
			return value
		end
		return nil
	end
	if type(value) ~= "number" or value ~= value then
		return nil
	end
	return math.clamp(value, rule.min, rule.max)
end

-- Номер дня и недели по времени UTC. Неделя начинается в понедельник (1 января 1970 был четверг).
function Schema.dayNumber(unixTime)
	return math.floor(unixTime / 86400)
end

function Schema.weekNumber(unixTime)
	return math.floor((Schema.dayNumber(unixTime) + 3) / 7)
end

-- Сбрасывает счётчики дня и недели, если наступил новый день или неделя.
-- Только вперёд: итог с прошлым временем (отложенный матч, часы другого сервера) не откатывает текущие
-- счётчики и засчитывается в текущий день и неделю (отчёт dot 105).
function Schema.rollRewards(data, unixTime)
	local r = data.rewards
	local day = Schema.dayNumber(unixTime)
	if type(r.day) ~= "number" or day > r.day then
		r.day = day
		r.firstMatchToday = false
	end
	local week = Schema.weekNumber(unixTime)
	if type(r.week) ~= "number" or week > r.week then
		r.week = week
		r.weekMatches = 0
		r.weekClaimed = {}
	end
end

-- Записывает итог матча в статистику и счётчики наград.
-- result: "win" | "lose" | "draw" | "left"; mode: "bot" | "pvp".
-- Возвращает, что изменилось, чтобы награды (Ж1) решили, что выдать:
--   { firstOfDay = true, если это первый законченный матч за день; weekMatches = матчей за неделю }
-- Вышедший из матча не получает ни матча в счётчик, ни первого матча дня.
function Schema.recordMatch(data, result, mode, unixTime)
	Schema.rollRewards(data, unixTime)
	local s = data.stats
	if result == "left" then
		s.left += 1
		return { firstOfDay = false, weekMatches = data.rewards.weekMatches }
	end
	s.matches += 1
	if result == "win" then
		s.wins += 1
	elseif result == "lose" then
		s.losses += 1
	else
		s.draws += 1
	end
	if mode == "pvp" then
		s.pvpMatches += 1
	else
		s.botMatches += 1
	end
	local r = data.rewards
	local firstOfDay = not r.firstMatchToday
	r.firstMatchToday = true
	r.weekMatches += 1
	return { firstOfDay = firstOfDay, weekMatches = r.weekMatches }
end

-- Добавляет валюту с потолком. Возвращает новый остаток или nil, если валюта неизвестна или сумма плохая.
function Schema.addCurrency(data, currency, amount)
	local info = Schema.Currencies[currency]
	if not info or type(amount) ~= "number" or amount ~= amount or amount < 0 or amount % 1 ~= 0 then
		return nil
	end
	local now = math.min((data.currencies[currency] or 0) + amount, info.max)
	data.currencies[currency] = now
	return now
end

-- Тратит валюту, только если её хватает. Возвращает true, если списано.
function Schema.spendCurrency(data, currency, amount)
	if not Schema.Currencies[currency] or type(amount) ~= "number" or amount ~= amount or amount < 0 or amount % 1 ~= 0 then
		return false
	end
	local have = data.currencies[currency] or 0
	if have < amount then
		return false
	end
	data.currencies[currency] = have - amount
	return true
end

-- Открывает облик. Возвращает true, если он открыт впервые.
function Schema.unlock(data, kind, id)
	if not Schema.UnlockKinds[kind] or type(id) ~= "string" or id == "" or #id > 64 then
		return false
	end
	local set = data.unlocks[kind]
	if set[id] then
		return false
	end
	set[id] = true
	return true
end

function Schema.isUnlocked(data, kind, id)
	local set = data.unlocks[kind]
	return set ~= nil and set[id] == true
end

-- Покупка за Robux: была ли уже выдана
function Schema.hasReceipt(data, purchaseId)
	for _, id in ipairs(data.purchases.receipts) do
		if id == purchaseId then
			return true
		end
	end
	return false
end

-- Запоминает выданную покупку, храня только последние MAX_RECEIPTS
function Schema.addReceipt(data, purchaseId)
	local list = data.purchases.receipts
	table.insert(list, purchaseId)
	while #list > Schema.MAX_RECEIPTS do
		table.remove(list, 1)
	end
end

-- Копия профиля для клиента: без служебного списка покупок
function Schema.forClient(data)
	local copy = Schema.deepCopy(data)
	copy.purchases = nil
	return copy
end

return Schema
