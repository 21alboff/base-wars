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

local function teleport(players, options)
	local lastErr = nil
	for attempt = 1, 3 do
		local ok, err = pcall(function()
			return TeleportService:TeleportAsync(game.PlaceId, players, options)
		end)
		if ok then
			return true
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
		players = still
		if #players == 0 then
			return false, "все вышли"
		end
	end
	return false, tostring(lastErr)
end

-- Перенести группу в новую комнату матча. Ждёт ответа Roblox (несколько секунд).
function Rooms.sendToMatch(players, config)
	local options = Instance.new("TeleportOptions")
	options.ShouldReserveServer = true
	options:SetTeleportData(config)
	return teleport(players, options)
end

-- Вернуть игроков в лобби (на любой публичный сервер игры)
function Rooms.backToLobby(players)
	local options = Instance.new("TeleportOptions")
	options:SetTeleportData({ backFromMatch = true })
	return teleport(players, options)
end

-- Описание матча, с которым игрок пришёл в комнату, или nil, причина
function Rooms.readConfig(player, levels, isRace)
	local ok, data = pcall(function()
		return player:GetJoinData()
	end)
	if not ok or type(data) ~= "table" then
		return nil, "нет данных входа"
	end
	if data.SourcePlaceId ~= game.PlaceId then
		return nil, "пришёл не из этой игры"
	end
	return Modes.checkConfig(data.TeleportData, levels, isRace)
end

-- Перенос не удался уже после того, как Roblox его принял (у игрока не загрузилось и т. п.)
function Rooms.onTeleportFailed(callback)
	local signal = TeleportService.TeleportInitFailed
	if not signal then
		return -- превью без Roblox (tests/preview): переносов там нет
	end
	signal:Connect(function(player, result, message)
		callback(player, tostring(result), tostring(message))
	end)
end

return Rooms
