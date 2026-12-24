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

-- Сколько людей в записи очереди: одиночка или группа друзей (members)
function Modes.sizeOf(entry)
	return entry.members and #entry.members or 1
end

-- Из очереди { {player, mode, difficulty, members?}, ... } выбирает записи, которых хватает на бой.
-- Группа друзей идёт целиком: в 1 на 1 двое друзей играют друг против друга, в 2 на 2 — вместе.
-- Первой идёт та сборка, чья первая запись встала в очередь раньше всех.
-- Возвращает mode, список номеров записей в очереди (по порядку очереди) или nil.
function Modes.pickGroup(queue)
	local best, bestMode = nil, nil
	for _, mode in ipairs(Modes.list) do
		if mode.ready then
			local mine = {}
			for i, entry in ipairs(queue) do
				if entry.mode == mode.id and Modes.sizeOf(entry) <= mode.humans then
					table.insert(mine, i)
				end
			end
			-- первая (по месту в очереди) сборка ровно на mode.humans человек: людей не больше 4,
			-- поэтому перебор короткий
			local function search(from, sum, picked)
				if sum == mode.humans then
					return table.clone(picked)
				end
				for k = from, #mine do
					local size = Modes.sizeOf(queue[mine[k]])
					if sum + size <= mode.humans then
						table.insert(picked, mine[k])
						local found = search(k + 1, sum + size, picked)
						table.remove(picked)
						if found then
							return found
						end
					end
				end
				return nil
			end
			for start = 1, #mine do
				if best and mine[start] >= best[1] then
					break
				end
				local found = search(start + 1, Modes.sizeOf(queue[mine[start]]), { mine[start] })
				if found then
					best, bestMode = found, mode.id
					break
				end
			end
		end
	end
	return bestMode, best
end

-- Самая лёгкая сложность из списка (order — от лёгкой к трудной). Нет ни одной из order — первая в списке.
function Modes.easiest(list, order)
	for _, id in ipairs(order) do
		if table.find(list, id) then
			return id
		end
	end
	return list[1]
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

-- Стороны для записей очереди: groups — списки людей (группа друзей или одиночка).
-- Друзья держатся одной стороны, если на ней хватает места; в 1 на 1 двое друзей — по разные стороны.
function Modes.splitGroups(modeId, groups)
	local mode = Modes.byId[modeId]
	local sides = { {}, {} }
	if not mode then
		return sides
	end
	local order = {}
	for i, g in ipairs(groups) do
		order[i] = { g = g, i = i }
	end
	table.sort(order, function(a, b)
		if #a.g ~= #b.g then
			return #a.g > #b.g
		end
		return a.i < b.i
	end)
	local maxSides = mode.vsBots and 1 or 2
	for _, item in ipairs(order) do
		local placed = false
		for side = 1, maxSides do
			if #sides[side] + #item.g <= mode.perSide then
				for _, who in ipairs(item.g) do
					table.insert(sides[side], who)
				end
				placed = true
				break
			end
		end
		if not placed then
			-- группа не помещается на одну сторону (друзья в 1 на 1): по одному на свободные места
			for _, who in ipairs(item.g) do
				for side = 1, maxSides do
					if #sides[side] < mode.perSide then
						table.insert(sides[side], who)
						break
					end
				end
			end
		end
	end
	return sides
end

-- Описание матча, которое лобби передаёт на сервер матча вместе с игроками.
-- races — расы игроков { [userId] = раса }: профиль на новом сервере может загрузиться не сразу.
-- classes — классы героев { [userId] = класс }: в профиле класса нет, без этого в комнате все были бы магами.
-- В данных переноса ключи таблиц должны быть строками, поэтому userId в races и classes записан строкой.
-- userIds — список номеров игроков или (groups = true) список групп, см. Modes.splitGroups
function Modes.makeConfig(modeId, userIds, difficulty, races, groups, classes)
	local sides = groups and Modes.splitGroups(modeId, userIds) or Modes.split(modeId, userIds)
	local raceList = {}
	for userId, race in pairs(races or {}) do
		raceList[tostring(userId)] = race
	end
	local classList = {}
	for userId, class in pairs(classes or {}) do
		classList[tostring(userId)] = class
	end
	return {
		v = Modes.CONFIG_VERSION,
		mode = modeId,
		sides = sides,
		difficulty = difficulty,
		races = raceList,
		classes = classList,
	}
end

-- Проверка описания матча на сервере матча. Возвращает чистую копию или nil, причина.
-- levels — допустимые сложности бота (Config.Bot.levels).
-- isRace — проверка расы (Races.isValid), isClass — проверка класса; без них расы и классы отбрасываются.
function Modes.checkConfig(cfg, levels, isRace, isClass)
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
	local clean = { mode = mode.id, sides = { {}, {} }, difficulty = nil, races = {}, classes = {} }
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
	-- комната открывается только под полную сборку режима: неполное описание — подделка или ошибка
	if count ~= mode.humans then
		return nil, "неверное число игроков"
	end
	if mode.vsBots and #clean.sides[2] > 0 then
		return nil, "против ботов люди только на одной стороне"
	end
	-- группы друзей: только из людей этого матча, от двух до четырёх, без повторов
	clean.parties = {}
	if type(cfg.parties) == "table" then
		for _, ids in ipairs(cfg.parties) do
			if type(ids) == "table" and #ids >= 2 and #ids <= 4 then
				local ok, once, list = true, {}, {}
				for _, id in ipairs(ids) do
					if not seen[id] or once[id] then
						ok = false
						break
					end
					once[id] = true
					table.insert(list, id)
				end
				if ok and #list == #ids then
					table.insert(clean.parties, list)
				end
			end
		end
	end
	if type(cfg.races) == "table" and isRace then
		for userId in pairs(seen) do
			local race = cfg.races[tostring(userId)]
			if type(race) == "string" and isRace(race) then
				clean.races[userId] = race
			end
		end
	end
	if type(cfg.classes) == "table" and isClass then
		for userId in pairs(seen) do
			local class = cfg.classes[tostring(userId)]
			if type(class) == "string" and isClass(class) then
				clean.classes[userId] = class
			end
		end
	end
	if mode.vsBots then
		local d = cfg.difficulty
		clean.difficulty = (type(d) == "string" and levels and levels[d]) and d or nil -- и "tutorial": учебный бой уходит в комнату, когда арена лобби занята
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

-- Место игрока на своей стороне по описанию матча (или nil)
function Modes.slotOf(cfg, userId)
	for side = 1, 2 do
		local i = table.find(cfg.sides[side], userId)
		if i then
			return i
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
