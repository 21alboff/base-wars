-- Script "LobbyServer" -> ServerScriptService.Server
-- Живая часть площади лобби (саму площадь строит Visuals/LobbyCastle):
--   1) победы над игроками уходят в общую таблицу (Shared.TopRules), и с сервера лобби, и из комнаты матча;
--   2) статуя в центре: лучший игрок по этой таблице, его облик в золоте, имя и счёт на табличках;
--   3) HD-модели построек (Visuals/LobbyHD) и гоблин вместо гоблина из деталей в кассе, когда модели загрузились;
--   4) караул у ворот замка за рекой: модели ставит сервер, сменяет клиент (LobbyLife);
--   5) кто как-то выпал с площади в ущелье или за стену, возвращается на точку появления.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local DataStoreService = game:GetService("DataStoreService")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local TopRules = require(Shared:WaitForChild("TopRules"))
local Server = script.Parent
local Profiles = require(Server:WaitForChild("Profiles"))
local Visuals = require(Server:WaitForChild("Visuals"))
local Heroes = require(Server:WaitForChild("Heroes"))

------------------------------------------------------------------
-- Таблица побед
------------------------------------------------------------------
local ONLINE = not (RunService:IsStudio() and game.PlaceId == 0) -- в неопубликованном файле хранилища нет
local store, storeError = nil, nil

-- Таблица побед. Roblox может не дать её с первого раза, поэтому просим снова перед каждой записью и чтением.
-- Бросает ошибку, если не дал: зовите внутри pcall.
local function getStore()
	if not store then
		local ok, result = pcall(DataStoreService.GetOrderedDataStore, DataStoreService, TopRules.STORE)
		if not ok then
			if storeError ~= tostring(result) then -- одну и ту же причину в журнал не повторяем
				storeError = tostring(result)
				warn("Таблица побед недоступна, попробуем снова: " .. storeError)
			end
			error(result, 0)
		end
		store, storeError = result, nil
	end
	return store
end

local written = {} -- [userId] = последнее записанное число
local wanted = {} -- [userId] = число, которое ждёт записи
local busy = {} -- [userId] = запись идёт

-- Пишет, пока число не окажется в таблице. После ошибки пауза растёт (7, 14, 28... до 112 с), чтобы не упереться
-- в лимиты Roblox. Игрок ушёл — ждать дольше обычной паузы незачем, и попыток остаётся не больше четырёх.
local function flush(userId)
	if busy[userId] then
		return
	end
	busy[userId] = true
	task.spawn(function()
		local fails, afterLeave = 0, 0
		while wanted[userId] and wanted[userId] > (written[userId] or 0) and afterLeave < 4 do
			local score = wanted[userId]
			local ok = pcall(function()
				getStore():UpdateAsync(tostring(userId), function(old)
					return math.max(tonumber(old) or 0, score) -- старый сервер не уменьшит число
				end)
			end)
			if ok then
				written[userId] = score
				fails = 0
			else
				fails += 1
				if not Players:GetPlayerByUserId(userId) then
					afterLeave += 1
				end
			end
			for i = 1, 2 ^ math.min(math.max(fails - 1, 0), 4) do
				if i > 1 and not Players:GetPlayerByUserId(userId) then
					break
				end
				task.wait(TopRules.WRITE_GAP)
			end
			if Players:GetPlayerByUserId(userId) then
				afterLeave = 0 -- вернулся на этот же сервер: снова пишем до конца
			end
		end
		busy[userId] = nil
		if not Players:GetPlayerByUserId(userId) then
			written[userId], wanted[userId] = nil, nil
		end
	end)
end

local function push(player, data)
	-- временная копия профиля (занят другим сервером или нет связи) в таблицу не идёт
	if not ONLINE or player.UserId <= 0 or Profiles.status(player) ~= "ok" then
		return
	end
	local score = TopRules.score(data)
	if score > (written[player.UserId] or 0) then
		wanted[player.UserId] = math.max(score, wanted[player.UserId] or 0)
		flush(player.UserId)
	end
end
Profiles.onLoaded(push)
Profiles.onReloaded(push)
Profiles.onChanged(push)

-- Игрок вышел: его числа больше не нужны. Идёт запись — уберёт flush; осталась незаписанная после ошибок — ещё попытка.
Players.PlayerRemoving:Connect(function(player)
	local userId = player.UserId
	if busy[userId] then
		return
	end
	if (wanted[userId] or 0) > (written[userId] or 0) then
		flush(userId)
	else
		written[userId], wanted[userId] = nil, nil
	end
end)

if require(Server:WaitForChild("Rooms")).isMatchServer() then
	return -- в комнате матча площадь только на пару секунд до боя: статуя и гоблин остаются простыми
end

------------------------------------------------------------------
-- Статуя
------------------------------------------------------------------
local LobbyCastle = require(Server.Visuals:WaitForChild("LobbyCastle"))
local LobbyStatue = require(Server.Visuals:WaitForChild("LobbyStatue"))
local castle = workspace:WaitForChild("LobbyCastle", 300)
if not castle then
	return
end

local function readTop()
	if ONLINE then
		local list = {}
		local ok = pcall(function()
			for _, e in ipairs(getStore():GetSortedAsync(false, 10):GetCurrentPage()) do
				table.insert(list, { userId = tonumber(e.key), score = e.value })
			end
		end)
		if ok then
			return list
		end
		if not RunService:IsStudio() then
			return nil -- таблица не ответила: статую не трогаем до следующего раза
		end
	end
	-- Studio без доступа к сохранениям: лучший из тех, кто сейчас на сервере
	local list = {}
	for _, p in ipairs(Players:GetPlayers()) do
		table.insert(list, { userId = p.UserId, score = TopRules.score(Profiles.get(p)) })
	end
	return list
end

local function setPlates(name, score)
	for _, d in ipairs(castle:GetChildren()) do
		local gui = d.Name == "TopPlate" and d:FindFirstChild("TopLabel")
		if gui then
			gui.PlayerName.Text = name
			gui.Score.Text = score
		end
	end
end

local shown = { userId = nil, score = nil, name = nil }
-- Таблица ответила, но победителей в ней нет (например, данные лидера удалили по его просьбе):
-- имя и облик убираем, на постамент возвращается безымянный страж
local function vacate()
	if not shown.userId then
		return -- страж и так стоит
	end
	local old = shown.folder
	table.clear(shown)
	setPlates(LobbyCastle.EMPTY_PLATE.name, LobbyCastle.EMPTY_PLATE.score)
	if old then
		old:Destroy()
	end
	require(Server.Visuals:WaitForChild("LobbyHD")).apply(LobbyStatue.knight(castle, Visuals.lobbyStatueFrame()))
end

local function refresh()
	local list = readTop()
	if not list then
		return -- таблица не ответила: всё остаётся как было
	end
	local best = TopRules.pick(list, shown.userId)
	if not best then
		vacate()
		return
	end
	if best.userId == shown.userId and best.score == shown.score then
		return
	end
	if best.userId ~= shown.userId then
		local okName, name = pcall(Players.GetNameFromUserIdAsync, Players, best.userId)
		if not okName then
			return -- нет связи: попробуем в следующий раз, прежняя статуя стоит
		end
		local fresh = Instance.new("Folder")
		fresh.Name = "TopPlayer"
		fresh.Parent = workspace
		local ok, err = pcall(LobbyStatue.ofPlayer, fresh, Visuals.lobbyStatueFrame(), best.userId)
		if not ok then
			fresh:Destroy()
			warn("Статуя лучшего игрока: " .. tostring(err))
			return
		end
		local old = shown.folder or castle:FindFirstChild("TopStatue") -- прежний лидер или безымянный страж
		if old then
			old:Destroy()
		end
		shown.folder, shown.name, shown.userId = fresh, name, best.userId
	end
	shown.score = best.score
	setPlates(shown.name, TopRules.winsText(best.score))
end

task.spawn(function()
	task.wait(5) -- первый игрок успевает загрузить профиль
	while true do
		local ok, err = pcall(refresh)
		if not ok then
			warn("Лучший игрок: " .. tostring(err))
		end
		task.wait(TopRules.REFRESH)
	end
end)

------------------------------------------------------------------
-- HD-модели города, замка и площади, гоблин в кассе
------------------------------------------------------------------
task.spawn(function()
	while not Visuals.worldBuilt do -- HD-модели загружаются вместе с миром
		task.wait(0.5)
	end
	local LobbyHD = require(Server.Visuals:WaitForChild("LobbyHD"))
	local done, all = LobbyHD.apply(castle)
	task.spawn(function() -- при медленной загрузке часть шаблонов приезжает позже мира: доставляем их следом
		for _ = 1, 10 do
			if done >= all then
				return
			end
			task.wait(20)
			done, all = LobbyHD.apply(castle)
		end
	end)
	pcall(require(Server.Visuals:WaitForChild("LobbyFolk")).share) -- модели жителей площади для клиентов
	local shop = castle:FindFirstChild("GoblinBank")
	if not shop then
		return
	end
	local HDModels = require(Server.Visuals:WaitForChild("HDModels"))
	local at, tall = shop:GetAttribute("SellerFrame"), LobbyCastle.BANK.sellerH
	for _, name in ipairs({ "Folk_Banker", "Goblin_Banker", "Goblin_Merchant" }) do -- нет ростовщика — стоит продавец из лавки героев
		local ok, seller = pcall(HDModels.fitNamed, name, at, { tall, tall, tall }, shop)
		if ok and seller then
			for _, d in ipairs(shop:GetChildren()) do
				if d.Name == "SellerPart" then
					d:Destroy()
				end
			end
			pcall(HDModels.fitNamed, "Prop_BankCoin", at, { 0.8, 0.8, 0.8 }, shop) -- монета в руке, её носит клиент
			seller:SetAttribute("HDName", name) -- от модели зависят позы рук (GoblinLife)
			seller.Name = "Seller" -- по этому имени его находит и оживляет клиент (GoblinLife)
			break
		end
	end
	local board = shop:FindFirstChild("Board")
	if board and game:GetService("ServerStorage").HDModels:FindFirstChild("Lobby_Bank") then
		board.Transparency = 1 -- у HD-кассы доска своя, остаётся надпись
	end
	for _, guard in ipairs(castle:GetChildren()) do -- огры-охранники
		if guard.Name == "BankGuard" then
			local h = guard:GetAttribute("Height")
			local placed, ogre
			for _, name in ipairs({ guard:GetAttribute("HDName"), guard:GetAttribute("Spare") }) do -- нет новой модели — стоит прежняя
				placed, ogre = pcall(HDModels.fitNamed, name, guard:GetAttribute("Frame") * CFrame.new(0, 0, -0.8), { h, h, h }, guard)
				if placed and ogre then
					guard:SetAttribute("HDName", name) -- от модели зависят позы (OgreLife)
					break
				end
			end
			if placed and ogre then
				ogre.Name = "Ogre" -- по этому имени его оживляет клиент (OgreLife)
				for _, d in ipairs(guard:GetChildren()) do
					if d.Name == "OgrePart" then
						d:Destroy()
					end
				end
			end
		end
	end
end)

------------------------------------------------------------------
-- Караул у ворот замка: две пары копейщиков Королевства. Ставим их по местам, а сменяет клиент (LobbyLife)
------------------------------------------------------------------
task.spawn(function()
	while not Visuals.worldBuilt do
		task.wait(0.5)
	end
	local far = castle:FindFirstChild("FarCastle")
	local frame = far and far:GetAttribute("GateFrame")
	if not frame then
		return
	end
	local Life = require(Shared:WaitForChild("LobbyLifeRules"))
	local holder = Instance.new("Model")
	holder.Name = "GateGuards"
	for slot = 1, 4 do
		local x, z = Life.guard(slot, Life.CYCLE - 1)
		local ok, root, model = pcall(Visuals.buildResident, "Kingdom", "Spear", 1, frame * CFrame.new(x, 0, z), holder)
		if ok and model then
			model:ScaleTo(model:GetScale() * Life.SCALE)
			model.Name = "Guard" .. slot
			model:SetAttribute("Slot", slot)
			model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- клиент берёт стража, когда он пришёл целиком
			for _, p in ipairs(model:GetDescendants()) do
				if p:IsA("BasePart") then
					p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = false, false, false, false
				end
			end
			if root then
				root.Anchored = true
			end
		elseif not ok then
			warn("Караул лобби: " .. tostring(root))
		end
	end
	holder.Parent = castle
end)

------------------------------------------------------------------
-- Выпавшие с площади
------------------------------------------------------------------
while true do
	task.wait(1)
	for _, player in ipairs(Players:GetPlayers()) do
		local function fell()
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			return root ~= nil and player:GetAttribute("MatchSide") == nil and player:GetAttribute("InHomeBase") == nil
				and player:GetAttribute("InTrials") == nil and Visuals.fellFromLobby(root.Position)
		end
		local spawn = workspace:FindFirstChild("LobbySpawn")
		if spawn and not player:GetAttribute("Teleporting") and fell() then
			task.spawn(Heroes.teleport, player, spawn.CFrame + Vector3.new(0, 4, 0), fell)
		end
	end
end
