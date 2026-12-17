-- Режимы боя, которые игрок выбирает в лобби, и подбор групп из очереди.
-- Без графики и сервисов Roblox: правила проверяет tests/modes.luau.
--
-- Каждый матч идёт на своём отдельном сервере (src/server/Rooms.lua). Лобби собирает группу из очереди,
-- резервирует сервер и переносит туда всю группу разом вместе с описанием матча (Modes.makeConfig).

local Modes = {}

-- humans — сколько людей нужно, чтобы начать; perSide — героев на стороне;
-- vsBots — вражеская сторона за ботами; ready — режим можно выбрать (false — карточка «скоро»)
Modes.list = {
	{
		id = "bot",
		short = "против бота", -- подпись на карточке
		name = "1 против бота",
		hint = "Один на один с ботом. Сложность выбираете сами.",
		humans = 1,
		perSide = 1,
		vsBots = true,
		ready = true,
	},
	{
		id = "duel",
		short = "против игрока", -- подпись на карточке
		name = "1 на 1",
		hint = "Против другого игрока.",
		humans = 2,
		perSide = 1,
		vsBots = false,
		ready = true,
	},
	{
		id = "team",
		short = "вдвоём против двоих", -- подпись на карточке
		name = "2 на 2",
		hint = "Вдвоём с напарником против двух игроков.",
		humans = 4,
		perSide = 2,
		vsBots = false,
		ready = true,
	},
	{
		id = "teambot",
		short = "вдвоём против ботов", -- подпись на карточке
		name = "2 против 2 ботов",
		hint = "Вдвоём с напарником против двух ботов.",
		humans = 2,
		perSide = 2,
		vsBots = true,
		ready = true,
	},
}

Modes.byId = {}
for i, mode in ipairs(Modes.list) do
	mode.order = i
	Modes.byId[mode.id] = mode
end

-- Сколько ждать прибытия всей группы на сервер матча, прежде чем начать с теми, кто есть
Modes.ARRIVE_TIMEOUT = 40
-- Через сколько секунд после конца матча всех возвращает в лобби (кнопка «В лобби» — раньше)
Modes.BACK_TO_LOBBY_AFTER = 20
-- Версия описания матча: сервер матча не примет описание другой версии
Modes.CONFIG_VERSION = 1

function Modes.get(id)
	return Modes.byId[id]
end

function Modes.isPlayable(id)
	local mode = Modes.byId[id]
	return mode ~= nil and mode.ready == true
end

-- Из очереди { {player, mode, difficulty}, ... } выбирает группу, готовую к бою.
-- Первой идёт та группа, чей первый участник встал в очередь раньше всех.
-- Возвращает mode, список номеров записей в очереди (по порядку очереди) или nil.
function Modes.pickGroup(queue)
	local byMode = {}
	for i, entry in ipairs(queue) do
		if Modes.isPlayable(entry.mode) then
			local list = byMode[entry.mode]
			if not list then
				list = {}
				byMode[entry.mode] = list
			end
			table.insert(list, i)
		end
	end
	local bestMode, bestList = nil, nil
	for modeId, list in pairs(byMode) do
		local need = Modes.byId[modeId].humans
		if #list >= need and (not bestList or list[1] < bestList[1]) then
			bestMode = modeId
			bestList = table.move(list, 1, need, 1, {})
		end
	end
	return bestMode, bestList
end

-- Стороны для группы людей: первая половина группы на синей стороне (1), вторая на красной (2).
-- Против ботов все люди на синей стороне. Возвращает { [1] = {...}, [2] = {...} }.
function Modes.split(modeId, group)
	local mode = Modes.byId[modeId]
	local sides = { {}, {} }
	if not mode then
		return sides
	end
	for i, who in ipairs(group) do
		local side
		if mode.vsBots then
			side = 1
		else
			side = (i <= mode.perSide) and 1 or 2
		end
		if #sides[side] < mode.perSide then
			table.insert(sides[side], who)
		end
	end
	return sides
end

-- Описание матча, которое лобби передаёт на сервер матча вместе с игроками.
-- races — расы игроков { [userId] = раса }: профиль на новом сервере может загрузиться не сразу.
-- В данных переноса ключи таблиц должны быть строками, поэтому userId в races записан строкой.
function Modes.makeConfig(modeId, userIds, difficulty, races)
	local sides = Modes.split(modeId, userIds)
	local raceList = {}
	for userId, race in pairs(races or {}) do
		raceList[tostring(userId)] = race
	end
	return {
		v = Modes.CONFIG_VERSION,
		mode = modeId,
		sides = sides,
		difficulty = difficulty,
		races = raceList,
	}
end

-- Проверка описания матча на сервере матча. Возвращает чистую копию или nil, причина.
-- levels — допустимые сложности бота (Config.Bot.levels).
-- isRace — проверка расы (Races.isValid); без неё расы из описания отбрасываются.
function Modes.checkConfig(cfg, levels, isRace)
	if type(cfg) ~= "table" or cfg.v ~= Modes.CONFIG_VERSION then
		return nil, "нет описания матча"
	end
	local mode = Modes.byId[cfg.mode]
	if not mode then
		return nil, "неизвестный режим"
	end
	if type(cfg.sides) ~= "table" then
		return nil, "нет сторон"
	end
	local clean = { mode = mode.id, sides = { {}, {} }, difficulty = nil, races = {} }
	local seen = {}
	local count = 0
	for side = 1, 2 do
		local list = cfg.sides[side]
		if list ~= nil and type(list) ~= "table" then
			return nil, "сторона не список"
		end
		for _, userId in ipairs(list or {}) do
			if type(userId) ~= "number" or userId ~= math.floor(userId) or seen[userId] then
				return nil, "плохой игрок"
			end
			if #clean.sides[side] >= mode.perSide then
				return nil, "на стороне слишком много игроков"
			end
			seen[userId] = true
			count += 1
			table.insert(clean.sides[side], userId)
		end
	end
	if count == 0 or count > mode.humans then
		return nil, "неверное число игроков"
	end
	if mode.vsBots and #clean.sides[2] > 0 then
		return nil, "против ботов люди только на одной стороне"
	end
	if type(cfg.races) == "table" and isRace then
		for userId in pairs(seen) do
			local race = cfg.races[tostring(userId)]
			if type(race) == "string" and isRace(race) then
				clean.races[userId] = race
			end
		end
	end
	if mode.vsBots then
		local d = cfg.difficulty
		clean.difficulty = (type(d) == "string" and levels and levels[d] and d ~= "tutorial") and d or nil
	end
	return clean
end

-- На какой стороне игрок по описанию матча (или nil, если его в матче нет)
function Modes.sideOf(cfg, userId)
	for side = 1, 2 do
		for _, id in ipairs(cfg.sides[side]) do
			if id == userId then
				return side
			end
		end
	end
	return nil
end

-- Все ли из описания уже на сервере. present — множество userId.
function Modes.allArrived(cfg, present)
	for side = 1, 2 do
		for _, id in ipairs(cfg.sides[side]) do
			if not present[id] then
				return false
			end
		end
	end
	return true
end

return Modes
