-- Комнаты матчей: каждый матч идёт на своём отдельном сервере Roblox (резервный сервер того же места).
--
-- Как это устроено:
--  * Обычный (публичный) сервер — это лобби. Игроки выбирают режим, лобби собирает группу из очереди
--    и переносит всю группу на новый резервный сервер вместе с описанием матча (Shared.Modes.makeConfig).
--  * Резервный сервер — комната одного матча. Он знает, кого ждать, ждёт их до Modes.ARRIVE_TIMEOUT,
--    играет один матч и возвращает всех на публичный сервер, то есть в лобби.
--  * Попасть на резервный сервер можно только с его кодом, а код знает лишь сервер лобби. Поэтому
--    описанию матча, пришедшему с переносом, на сервере комнаты можно верить (и оно ещё проверяется).
--  * В Studio переносов между серверами нет: там лобби по-старому запускает бой на своей арене.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Modes"))

local Rooms = {}

-- Этот сервер — комната матча (резервный сервер без владельца), а не лобби
function Rooms.isMatchServer()
	local id, owner = game.PrivateServerId, game.PrivateServerOwnerId
	return type(id) == "string" and id ~= "" and owner == 0
end

-- Переносы работают только в опубликованной игре, не в Studio
function Rooms.canTeleport()
	local ok, studio = pcall(function()
		return RunService:IsStudio()
	end)
	return ok and not studio and type(game.PlaceId) == "number" and game.PlaceId ~= 0
end

-- wholeGroup: переносить только всех сразу. Если кто-то вышел, пока ждали, повтора не будет:
-- билет комнаты рассчитан на всю группу (отчёт dot 83), лобби само вернёт остаток в очередь.
-- stillValid(): спрашивается перед каждой попыткой; false — перенос больше не нужен (его отменили)
local function teleport(players, options, wholeGroup, stillValid)
	local lastErr = nil
	for attempt = 1, 3 do
		if stillValid and not stillValid() then
			return false, "перенос отменён"
		end
		local ok, err = pcall(function()
			return TeleportService:TeleportAsync(game.PlaceId, players, options)
		end)
		if ok then
			return true, nil, err -- err здесь — ответ Roblox (TeleportAsyncResult)
		end
		lastErr = err
		task.wait(attempt * 2)
		-- кто вышел из игры, пока ждали, того больше не переносим
		local still = {}
		for _, p in ipairs(players) do
			if p.Parent == Players then
				table.insert(still, p)
			end
		end
		if #still == 0 then
			return false, "все вышли"
		end
		if wholeGroup and #still < #players then
			return false, "кто-то вышел из игры"
		end
		players = still
	end
	return false, tostring(lastErr)
end

-- Перенести группу в новую комнату матча. Ждёт ответа Roblox (несколько секунд).
-- Возвращает ok, ошибка, код комнаты (по нему можно догнать группу, если у кого-то перенос сорвался).
function Rooms.sendToMatch(players, config)
	local options = Instance.new("TeleportOptions")
	options.ShouldReserveServer = true
	options:SetTeleportData(config)
	local ok, err, result = teleport(players, options, true)
	local code = nil
	if ok and result then
		pcall(function()
			code = result.ReservedServerAccessCode
		end)
	end
	return ok, err, code
end

-- Догнать свою группу: перенести игрока в уже открытую комнату матча по её коду
function Rooms.joinRoom(player, code, config, stillValid)
	local options = Instance.new("TeleportOptions")
	options.ReservedServerAccessCode = code
	options:SetTeleportData(config)
	return teleport({ player }, options, false, stillValid)
end

-- Вернуть игроков в лобби (на любой публичный сервер игры). parties — группы друзей (списки userId):
-- в лобби их соберут заново. Все переданные игроки попадают на один сервер.
-- classes — классы героев { [строка userId] = класс }: в лобби класс остаётся прежним (он важнее сохранённого в профиле).
function Rooms.backToLobby(players, parties, attempt, classes)
	local options = Instance.new("TeleportOptions")
	options:SetTeleportData({ backFromMatch = true, parties = parties, room = game.PrivateServerId, attempt = attempt, classes = classes })
	return teleport(players, options)
end

-- Класс героя, с которым игрок вернулся из комнаты матча (или nil; проверяет его Heroes.setClass)
function Rooms.readBackClass(player)
	local ok, data = pcall(function()
		return player:GetJoinData()
	end)
	local t = ok and type(data) == "table" and data.SourcePlaceId == game.PlaceId and data.TeleportData
	if type(t) ~= "table" or t.backFromMatch ~= true or type(t.classes) ~= "table" then
		return nil
	end
	return t.classes[tostring(player.UserId)]
end

-- Группы друзей, с которыми игрок вернулся из комнаты матча: список списков userId или nil;
-- второе значение — номер комнаты: по нему лобби отличает один матч от другого с тем же составом
function Rooms.readBackParties(player)
	local ok, data = pcall(function()
		return player:GetJoinData()
	end)
	if not ok or type(data) ~= "table" or data.SourcePlaceId ~= game.PlaceId then
		return nil
	end
	local t = data.TeleportData
	if type(t) ~= "table" or t.backFromMatch ~= true or type(t.parties) ~= "table" then
		return nil
	end
	local out = {}
	for _, ids in ipairs(t.parties) do
		if type(ids) == "table" and #ids >= 2 and #ids <= 4 then
			local clean = {}
			for _, id in ipairs(ids) do
				if type(id) == "number" then
					table.insert(clean, id)
				end
			end
			if #clean == #ids then
				table.insert(out, clean)
			end
		end
	end
	local room = type(t.room) == "string" and #t.room <= 100 and t.room or ""
	return out, room
end

-- Описание матча, с которым игрок пришёл в комнату, или nil, причина
function Rooms.readConfig(player, levels, isRace, isClass)
	local ok, data = pcall(function()
		return player:GetJoinData()
	end)
	if not ok or type(data) ~= "table" then
		return nil, "нет данных входа"
	end
	if data.SourcePlaceId ~= game.PlaceId then
		return nil, "пришёл не из этой игры"
	end
	return Modes.checkConfig(data.TeleportData, levels, isRace, isClass)
end

-- Перенос не удался уже после того, как Roblox его принял (у игрока не загрузилось и т. п.)
function Rooms.onTeleportFailed(callback)
	local signal = TeleportService.TeleportInitFailed
	if not signal then
		return -- превью без Roblox (tests/preview): переносов там нет
	end
	signal:Connect(function(player, result, message, _placeId, options)
		-- номер попытки переноса из её данных (Rooms.sendToMatch): по нему отличаем старый отказ от нового
		-- kind: "back" — возврат в лобби, "match" — перенос в комнату, nil — не наш перенос
		local attempt, kind = nil, nil
		if options then
			local ok, data = pcall(function()
				return options:GetTeleportData()
			end)
			if ok and type(data) == "table" then
				kind = data.backFromMatch == true and "back" or (data.mode ~= nil and "match" or nil)
				if type(data.attempt) == "number" then
					attempt = data.attempt
				end
			end
		end
		callback(player, tostring(result), tostring(message), attempt, kind)
	end)
end

return Rooms
