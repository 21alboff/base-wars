-- Script "LobbyShopServer" -> ServerScriptService.Server
-- Лавка гоблина в лобби: покупки за печати и выдача товаров за Robux. Товары, цены и правила — Shared.Economy,
-- номера товаров Robux — Shared.ShopProducts. Окно рисует клиент (LobbyShopUI) по копии профиля.
--
-- LobbyShopRemotes.Request: клиент -> сервер ("open") | ("buy", id, key, requestId, price) | ("exchange", nil, nil, requestId)
--                           сервер -> клиент { ok, text, request } — ответ на покупку; paid = true — выдан товар за Robux
-- Этот скрипт работает и в комнатах матчей: Roblox может прислать оплату на любой сервер, куда зашёл игрок.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Economy = require(Shared:WaitForChild("Economy"))
local Looks = require(Shared:WaitForChild("BuildingLooks"))
local Products = require(Shared:WaitForChild("ShopProducts"))
local Profiles = require(script.Parent:WaitForChild("Profiles"))

local remotes = Instance.new("Folder")
remotes.Name = "LobbyShopRemotes"
local RequestEvent = Instance.new("RemoteEvent")
RequestEvent.Name = "Request"
RequestEvent.Parent = remotes
remotes.Parent = ReplicatedStorage

local BUY_GAP = 0.4
local lastBuy = {}
local lastRequest = {} -- номер последнего принятого запроса: его повтор второй раз не списывает

-- Предложение дня выбирает сервер: при загрузке профиля и когда игрок открывает лавку
local function rollDeal(player)
	local data = Profiles.get(player)
	if data and data.shop.deal.day < Economy.dayOf(os.time()) then
		Profiles.update(player, function(d)
			Economy.rollDeal(d, os.time())
		end)
	end
end
Profiles.onLoaded(rollDeal)

-- Покупка (id, key) или обмен монет всех замков на печати (id = nil)
-- Куплен облик здания: замок, если он стоит, обновит HomeBase.Architect
local function noteLook(player, id)
	if Looks.parse(id) then
		player:SetAttribute("LookBought", (player:GetAttribute("LookBought") or 0) + 1)
	end
end

local function deal(player, exchange, id, key, requestId, price)
	if type(requestId) ~= "number" or requestId % 1 ~= 0 or requestId < 1 or requestId > 999999 then
		return
	end
	local now = os.clock()
	if now - (lastBuy[player] or -99) < BUY_GAP then
		RequestEvent:FireClient(player, { ok = false, text = "Слишком быстро, нажмите ещё раз.", request = requestId })
		return
	end
	if lastRequest[player] == requestId then
		return
	end
	lastBuy[player] = now
	lastRequest[player] = requestId
	local status = Profiles.status(player)
	-- временная копия профиля пропадёт, когда загрузится настоящий: печати на ней не тратим
	if (status ~= "ok" and status ~= "offline") or Profiles.isBusy(player) then
		RequestEvent:FireClient(player, { ok = false, text = "Прогресс ещё загружается, попробуйте чуть позже.", request = requestId })
		return
	end
	if not exchange and (type(id) ~= "string" or #id > 40 or type(key) ~= "string" or #key > 60
		or type(price) ~= "number" or price ~= price) then
		return
	end
	-- обмен: price — сколько печатей было на кнопке, больше не меняем (в полночь дневной предел обнуляется)
	if exchange and (type(price) ~= "number" or price % 1 ~= 0 or price < 1 or price > Economy.EXCHANGE_CAP) then
		return
	end
	local ok, text = Profiles.update(player, function(data)
		if exchange then
			if Economy.exchangeOffer(data, os.time()).locked then
				return false, Economy.EXCHANGE_LOCKED .. "."
			end
			local got = Economy.exchange(data, os.time(), nil, price)
			return got > 0, got > 0 and string.format("Печати за монеты: +%d", got) or "Менять пока нечего."
		end
		return Economy.buy(data, id, key, player:GetAttribute("Race") or data.lastRace, os.time(), price)
	end)
	-- печати потрачены: сначала запись, потом «куплено»
	local unsaved = ok == true and status == "ok" and not Profiles.saveNow(player)
	if ok == true and not exchange then
		noteLook(player, id)
	end
	RequestEvent:FireClient(player, { ok = ok == true, text = text, unsaved = unsaved, request = requestId })
end

RequestEvent.OnServerEvent:Connect(function(player, action, id, key, requestId, price)
	if action == "open" then
		rollDeal(player)
	elseif action == "buy" then
		deal(player, false, id, key, requestId, price)
	elseif action == "exchange" then
		deal(player, true, nil, nil, requestId, price)
	end
end)
Players.PlayerRemoving:Connect(function(player)
	lastBuy[player] = nil
	lastRequest[player] = nil
end)

------------------------------------------------------------------
-- Товары за Robux
------------------------------------------------------------------
local keyOf = {} -- номер товара -> ключ
for key, productId in pairs(Products) do
	if productId ~= 0 then
		if keyOf[productId] then
			warn("Лавка: один номер товара у " .. key .. " и " .. keyOf[productId] .. ", исправьте ShopProducts")
		end
		keyOf[productId] = key
	end
end

MarketplaceService.ProcessReceipt = function(receiptInfo)
	local key = keyOf[receiptInfo.ProductId]
	if not key then
		warn("Лавка: оплачен неизвестный товар " .. tostring(receiptInfo.ProductId) .. ", впишите его в ShopProducts")
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local text = nil
	local decision = Profiles.processReceipt(receiptInfo, function(_, data)
		local ok, name = Economy.grantPaid(data, key, os.time())
		text = name
		return ok
	end)
	local player = Players:GetPlayerByUserId(receiptInfo.PlayerId)
	if player and text and decision == Enum.ProductPurchaseDecision.PurchaseGranted then
		noteLook(player, key)
		RequestEvent:FireClient(player, { ok = true, paid = true, text = text })
	end
	return decision
end
