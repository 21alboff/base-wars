-- ModuleScript "Profiles" -> ServerScriptService.Server
-- Профиль игрока: всё, что остаётся между заходами (валюты, облики, база, Арена, статистика, настройки).
-- Что именно хранится, описано в Shared.ProfileSchema. Запись в DataStore с замком сессии — в SessionStore.
--
-- Другие серверные скрипты пользуются только функциями ниже, а не DataStore напрямую:
--   local Profiles = require(ServerScriptService.Server.Profiles)
--   Profiles.addCurrency(player, "seals", 50, "match")
--   if Profiles.spend(player, "seals", 300, "shop") then Profiles.unlock(player, "banners", "lion") end
--   local data = Profiles.get(player) -- только чтение; менять через Profiles.update(player, function(data) ... end)
--
-- Если место не опубликовано или в Studio выключен доступ к API, профиль живёт только в памяти до конца
-- запуска, а игрок видит надпись, что сохранение выключено. В настоящей игре при сбое загрузки профиль
-- открывается «только для чтения»: игра идёт, но ничего не записывается, чтобы не затереть настоящий прогресс.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")

local Schema = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ProfileSchema"))
local MatchRewards = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MatchRewards"))
local PlayerStats = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PlayerStats"))
local TestMode = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("TestMode"))
local SessionStore = require(script:WaitForChild("SessionStore"))

local Profiles = {}
Profiles.Schema = Schema

local STORE_NAME = "PlayerProfile_v1"
local AUTOSAVE_EVERY = 60 -- секунд; заодно обновляет метку сессии
local SEND_DELAY = 0.2 -- изменения за это время уходят клиенту одной пачкой
local MAX_BYTES = 3500000 -- предел записи DataStore 4 МБ, оставляем запас

------------------------------------------------------------------
-- Хранилище: DataStore или память
------------------------------------------------------------------
-- "online"  — пишем в DataStore;
-- "offline" — Studio без публикации или без доступа к API: только память до конца запуска.
local mode = "online"
local store
local offlineReason = nil

local function goOffline(reason)
	if mode == "offline" then
		return
	end
	mode = "offline"
	offlineReason = reason
	store = SessionStore.memoryStore()
	warn("Сохранение прогресса выключено: " .. reason)
end

-- Получить хранилище. Не вышло при запуске сервера — пробуем снова перед каждым запросом (отчёт dot 251):
-- иначе один сбой оставил бы сервер без сохранения до закрытия.
local function openStore()
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok then
		store = result
	elseif RunService:IsStudio() then
		goOffline("в Studio нет доступа к DataStore: " .. tostring(result))
	else
		warn("DataStore недоступен: " .. tostring(result))
	end
end

if RunService:IsStudio() and game.PlaceId == 0 then
	goOffline("место не опубликовано (File → Publish to Roblox)")
else
	openStore()
end

local JOB_ID = game.JobId ~= "" and game.JobId or ("studio-" .. HttpService:GenerateGUID(false))

local sessions = SessionStore.new({
	store = {
		-- Прослойка: если в Studio запрос отклонён из-за выключенного доступа к API, переходим на память
		UpdateAsync = function(_, key, transform)
			if not store then
				openStore() -- в Studio может и перейти на память
			end
			if mode == "offline" then
				return store:UpdateAsync(key, transform)
			end
			if not store then
				error("DataStore недоступен")
			end
			local ok, result = pcall(store.UpdateAsync, store, key, transform)
			if ok then
				return result
			end
			local text = tostring(result)
			if RunService:IsStudio() and (text:find("Studio") or text:find("API") or text:find("publish")) then
				goOffline("в Studio выключен доступ к API (Game Settings → Security → Enable Studio Access to API Services)")
				return store:UpdateAsync(key, transform)
			end
			error(text, 0)
		end,
	},
	jobId = JOB_ID,
	now = os.time,
	wait = task.wait,
	warn = warn,
})

------------------------------------------------------------------
-- Связь с клиентом
------------------------------------------------------------------
local remotes = Instance.new("Folder")
remotes.Name = "ProfileRemotes"
local SnapshotEvent = Instance.new("RemoteEvent")
SnapshotEvent.Name = "Snapshot" -- сервер -> клиент: { profile, status, note }; клиент -> сервер: прошу прислать
SnapshotEvent.Parent = remotes
local SettingEvent = Instance.new("RemoteEvent")
SettingEvent.Name = "SetSetting" -- клиент -> сервер: ключ настройки, значение
SettingEvent.Parent = remotes
local RewardEvent = Instance.new("RemoteEvent")
RewardEvent.Name = "MatchReward" -- сервер -> клиент: итог наград матча или ответ на «взять награду»
RewardEvent.Parent = remotes
local ClaimEvent = Instance.new("RemoteEvent")
ClaimEvent.Name = "ClaimReward" -- клиент -> сервер: id следующей награды пути, которую берём за печати
ClaimEvent.Parent = remotes
remotes.Parent = ReplicatedStorage

------------------------------------------------------------------
-- Профили игроков на этом сервере
------------------------------------------------------------------
-- entry = { data, session, status, key, dirty, sendQueued, joinedAt, saving, released,
--   busy = true — здесь временная копия, настоящий профиль догружаем; failed = true — не «занят», а ошибка хранилища,
--   test = копия для тестового режима: пока она есть, игра читает и меняет её, а записывается по-прежнему data }
-- status: "loading" | "ok" | "offline" | "readonly"
local entries = {}
local reloadWhenFree -- описано ниже, рядом с loadPlayer
local finishRelease -- запись ушедшего игрока, описана ниже
local takeResults -- внести итоги из почтового ящика, описано там же
local loadedEvent = Instance.new("BindableEvent")
local reloadedEvent = Instance.new("BindableEvent") -- занятый профиль догрузился вместо временной копии
local changedEvent = Instance.new("BindableEvent") -- профиль игрока изменился (передаётся игрок)

local function keyFor(player)
	return "p_" .. player.UserId
end

-- Прогресс, который видит игра: копия тестового режима или настоящий
local function view(entry)
	return entry.test or entry.data
end

local function statusNote(entry)
	if entry.test then
		return "Тестовый режим: валюта не кончается, прогресс не сохраняется. Ваш настоящий прогресс не меняется."
	elseif entry.status == "offline" then
		return "Сохранение выключено: " .. (offlineReason or "нет доступа к DataStore") .. ". Прогресс держится до конца запуска."
	elseif entry.status == "readonly" and entry.failed then
		return "Не удалось загрузить прогресс. Пробуем ещё раз сами. Играть можно, но награды пока не гарантированы."
	elseif entry.status == "readonly" and entry.busy then
		return "Ваш прогресс ещё занят другим сервером. Пробуем загрузить его сами. Играть можно, но награды пока не гарантированы."
	elseif entry.status == "readonly" then
		return "Не удалось загрузить прогресс. Играть можно, но изменения не сохранятся. Перезайдите позже."
	end
	return nil
end

local function updateLeaderstats(player, data)
	local stats = player:FindFirstChild("leaderstats")
	if not stats then
		stats = Instance.new("Folder")
		stats.Name = "leaderstats"
		local seals = Instance.new("IntValue")
		seals.Name = "Печати"
		seals.Parent = stats
		local wins = Instance.new("IntValue")
		wins.Name = "Победы"
		wins.Parent = stats
		stats.Parent = player
	end
	stats["Печати"].Value = data.currencies.seals or 0
	stats["Победы"].Value = data.stats.wins or 0
	player:SetAttribute("ProfileReady", true)
end

local function sendSnapshot(player, entry)
	if not entry.data or player.Parent ~= Players then
		return
	end
	SnapshotEvent:FireClient(player, {
		profile = Schema.forClient(view(entry)),
		status = entry.test and "offline" or entry.status,
		test = entry.test ~= nil,
		note = statusNote(entry),
	})
end

-- Отметить изменения: попадут в следующее сохранение и уйдут клиенту одной пачкой
local function touched(player, entry)
	entry.dirty = true
	updateLeaderstats(player, view(entry))
	changedEvent:Fire(player)
	if entry.sendQueued then
		return
	end
	entry.sendQueued = true
	task.delay(SEND_DELAY, function()
		entry.sendQueued = false
		sendSnapshot(player, entry)
	end)
end

local function flushPlayTime(entry)
	local now = os.clock()
	if entry.playClock then
		entry.data.stats.playSeconds += math.floor(now - entry.playClock)
	end
	entry.playClock = now
end

-- Записывает профиль. release = true: игрок ушёл, снимаем метку сессии.
local function saveEntry(player, entry, release)
	if entry.status ~= "ok" and entry.status ~= "offline" then
		return false
	end
	if entry.released then
		return true
	end
	while entry.saving do
		task.wait(0.1)
	end
	if entry.released then
		return true
	end
	entry.saving = true
	flushPlayTime(entry)
	local size = #HttpService:JSONEncode(entry.data)
	if size > MAX_BYTES then
		warn(("Профиль %s слишком большой (%d байт), не сохраняем"):format(entry.key, size))
		entry.saving = false
		return false
	end
	entry.dirty = false
	local status, inbox = sessions:save(entry.key, entry.session, entry.data, release, entry.taken)
	entry.saving = false
	if status == "ok" then
		entry.lockAt = os.time() -- метка сессии обновлена этой записью
		if release then
			entry.released = true
		elseif #inbox > 0 then
			-- другой сервер дописал итог матча, пока профиль открыт здесь: вносим, следующая запись очистит ящик
			takeResults(entry, entry.data, inbox)
			touched(player, entry)
		end
		return true
	end
	entry.dirty = true
	if status == "lost" then
		-- Профиль забрал другой сервер: эта копия устарела, писать её нельзя
		entry.status = "readonly"
		entry.released = true
		if player.Parent == Players then
			player:Kick("Ваш прогресс открыт на другом сервере. Зайдите в игру заново.")
		end
	end
	return false
end

-- Итоги матчей, не посчитанные из-за сбоя, досчитываем при входе. Новая ошибка входу не мешает.
local function flushPending(data)
	local ok, err = pcall(PlayerStats.flushPending, data, MatchRewards, warn)
	if not ok then
		warn("Отложенные итоги не досчитаны: " .. tostring(err))
	end
end

-- Итоги матчей, законченных, пока настоящего профиля здесь нет (грузится, занят другим сервером, хранилище
-- не ответило). Ждут в entry.waiting и сразу же уходят в почтовый ящик профиля (SessionStore.post), чтобы не
-- пропасть, если игрок выйдет до догрузки (отчёты dot 121 и 131). Ключ матча не даёт задвоить.
local WAITING_MAX = 10
local unposted = {} -- entry -> true: есть итоги, ещё не записанные в ящик

-- Внести итоги в настоящий профиль. entry.taken — ключи, которые следующая запись уберёт из ящика.
takeResults = function(entry, data, items)
	entry.taken = entry.taken or {}
	for _, item in ipairs(items) do
		if type(item) == "table" and type(item.key) == "string" and not entry.taken[item.key] then
			if not MatchRewards.isSeen(data, item.key) then
				item.race = item.race or data.lastRace
				PlayerStats.queueResult(data, item)
			end
			entry.taken[item.key] = true
		end
	end
	flushPending(data)
end

-- Профиль загружен: внести всё, что лежало в ящике и ждало здесь
local function takeAll(entry, data, inbox)
	takeResults(entry, data, inbox or {})
	takeResults(entry, data, entry.waiting or {})
	entry.waiting = nil
	unposted[entry] = nil
end

-- Записать ждущие итоги в ящик. true, если незаписанных не осталось.
local function postWaiting(entry)
	while entry.posting do
		task.wait(0.1)
	end
	if not unposted[entry] then
		return true
	end
	entry.posting = true
	local items = table.clone(entry.waiting)
	local ok = sessions:post(entry.key, items)
	entry.posting = false
	if ok and (not entry.waiting or #entry.waiting == #items) then
		unposted[entry] = nil
	end
	return unposted[entry] == nil
end

-- Настоящий профиль не загрузился (занят другим сервером или хранилище не ответило): пробуем снова, пока игрок
-- здесь. Получилось — он заменяет пустую копию «только для чтения» (её награды и так не сохранялись).
local RELOAD_EVERY = 20 -- первая пауза, дальше растёт до RELOAD_MAX
local RELOAD_MAX = 60
reloadWhenFree = function(player, entry)
	local pause = RELOAD_EVERY
	while true do
		task.wait(pause)
		pause = math.min(pause * 1.5, RELOAD_MAX)
		if entries[player] ~= entry or player.Parent ~= Players then
			return
		end
		local status, loaded, session, inbox = sessions:load(entry.key)
		if entries[player] ~= entry or player.Parent ~= Players then
			if status == "ok" then
				sessions:save(entry.key, session, loaded, true) -- ушёл, пока грузили: сразу отпускаем
			end
			return
		end
		if status == "ok" then
			local data = Schema.migrate(loaded)
			data.meta.lastJoin = os.time()
			takeAll(entry, data, inbox)
			Schema.rollRewards(data, os.time())
			entry.data = data
			entry.session = session
			entry.lockAt = os.time()
			entry.status = mode == "offline" and "offline" or "ok"
			entry.busy = false
			entry.failed = false
			entry.playClock = os.clock()
			touched(player, entry) -- новый снимок клиенту, надетые облики, таблица игроков
			reloadedEvent:Fire(player)
			return
		end
		entry.failed = status ~= "busy"
	end
end

local function loadPlayer(player)
	local key = keyFor(player)
	local entry = { key = key, status = "loading" }
	entries[player] = entry

	local status, loaded, session, inbox = sessions:load(key)
	local data
	if status == "ok" then
		data = Schema.migrate(loaded)
		entry.session = session
		entry.lockAt = os.time()
		entry.status = mode == "offline" and "offline" or "ok"
	else
		warn(("Профиль %s не загружен: %s"):format(key, tostring(loaded)))
		data = Schema.defaults()
		entry.status = "readonly"
		entry.busy = true
		entry.failed = status ~= "busy"
	end
	local now = os.time()
	if data.meta.created == 0 then
		data.meta.created = now
	end
	data.meta.lastJoin = now
	data.meta.joins += 1
	if status == "ok" then
		takeAll(entry, data, inbox) -- до rollRewards: бонус дня достаётся дню самого матча
	end
	Schema.rollRewards(data, now)
	entry.data = data
	entry.playClock = os.clock()

	if entries[player] ~= entry or player.Parent ~= Players then
		-- Игрок ушёл, пока профиль грузился: сразу отпускаем
		saveEntry(player, entry, true)
		if unposted[entry] then
			task.spawn(finishRelease, player, entry) -- не загрузился: итоги идут в ящик
		end
		return
	end
	updateLeaderstats(player, data)
	entry.dirty = true
	sendSnapshot(player, entry)
	loadedEvent:Fire(player)
	if entry.busy then
		task.spawn(reloadWhenFree, player, entry)
	end
end

-- Профили ушедших игроков, ещё не записанные окончательно. Регистрируются сразу при выходе, до первой
-- попытки записи, и снимаются только после неё: закрытие сервера (BindToClose) видит их в любой момент.
-- Пока игрок здесь, его профиль по-прежнему доступен Profiles.get / update: другие обработчики выхода
-- (BattleServer пишет «вышел из матча») успевают внести своё до записи (отчёт dot 83).
local releasing = {} -- entry -> player
local leaving = {} -- player -> entry
-- Паузы между повторами (с). Повторяем, только пока метка сессии заведомо наша: с последней удачной записи
-- прошло меньше lockStale минус запас на сам запрос (до ~15 с повторов внутри SessionStore) — дальше
-- метку может забрать другой сервер, и писать эту копию поздно (отчёт dot 91).
local RELEASE_RETRY = { 5, 10, 20, 30, 30, 40, 60 }
local LOCK_MARGIN = 30

local function lockStillOurs(entry)
	return os.time() - (entry.lockAt or 0) < sessions.lockStale - LOCK_MARGIN
end

finishRelease = function(player, entry)
	-- сначала дадим доработать остальным обработчикам PlayerRemoving этого же кадра
	task.wait()
	-- итоги для ящика: метка не нужна, поэтому повторяем все паузы
	if not postWaiting(entry) then
		for _, pause in ipairs(RELEASE_RETRY) do
			task.wait(pause)
			if postWaiting(entry) then
				break
			end
		end
		if unposted[entry] then
			warn(("Профиль %s: итоги матчей так и не записаны после выхода игрока"):format(entry.key))
			unposted[entry] = nil
		end
	end
	if entry.data and not saveEntry(player, entry, true) then
		for _, pause in ipairs(RELEASE_RETRY) do
			if entry.released or entry.status ~= "ok" then
				break -- записано, или профиль забрал другой сервер (тогда писать нельзя)
			end
			task.wait(pause)
			if not lockStillOurs(entry) then
				break -- метку уже могут забрать: запись могла бы затереть данные нового сервера
			end
			if saveEntry(player, entry, true) then
				break
			end
		end
		if not entry.released and entry.status == "ok" then
			warn(("Профиль %s так и не записан после выхода игрока"):format(entry.key))
		end
	end
	releasing[entry] = nil
	if leaving[player] == entry then
		leaving[player] = nil
	end
end

local function releasePlayer(player)
	local entry = entries[player]
	if not entry then
		return
	end
	entries[player] = nil
	-- Профиль ещё грузится: loadPlayer сам отпустит его, увидев, что игрок ушёл
	if not entry.data then
		return
	end
	releasing[entry] = player
	leaving[player] = entry
	task.spawn(finishRelease, player, entry)
end

-- Профиль игрока здесь или уходящего (ещё не записан окончательно)
local function entryOf(player)
	local entry = entries[player]
	if entry then
		return entry
	end
	entry = leaving[player]
	if entry and not entry.released then
		return entry
	end
	return nil
end

------------------------------------------------------------------
-- Функции для других скриптов
------------------------------------------------------------------
-- Профиль, если уже загружен. Только для чтения.
function Profiles.get(player)
	local entry = entryOf(player)
	return entry and view(entry)
end

-- Ждёт загрузки профиля (по умолчанию до 30 секунд)
function Profiles.waitFor(player, timeout)
	local deadline = os.clock() + (timeout or 30)
	while player.Parent == Players and os.clock() < deadline do
		local entry = entries[player]
		if entry and entry.data then
			return view(entry)
		end
		task.wait(0.1)
	end
	return Profiles.get(player)
end

-- Вызывает fn(player, data) для каждого, чей профиль загрузился (и для уже загруженных)
function Profiles.onLoaded(fn)
	for player, entry in pairs(entries) do
		if entry.data then
			task.spawn(fn, player, view(entry))
		end
	end
	-- BindableEvent копирует таблицы, поэтому передаём игрока, а профиль берём здесь
	return loadedEvent.Event:Connect(function(player)
		local data = Profiles.get(player)
		if data then
			fn(player, data)
		end
	end)
end

-- Вызывает fn(player, data), когда настоящий профиль заменил временную копию (был занят другим сервером)
function Profiles.onReloaded(fn)
	return reloadedEvent.Event:Connect(function(player)
		local data = Profiles.get(player)
		if data then
			fn(player, data)
		end
	end)
end

-- Сейчас у игрока временная копия: настоящий профиль занят или не загрузился, пробуем загрузить его снова
function Profiles.isBusy(player)
	local entry = entries[player]
	return entry ~= nil and entry.busy == true
end

-- Вызывает fn(player, data) после каждого изменения профиля (например, чтобы показать надетые облики)
function Profiles.onChanged(fn)
	return changedEvent.Event:Connect(function(player)
		local data = Profiles.get(player)
		if data then
			fn(player, data)
		end
	end)
end

-- "ok" | "offline" | "readonly" | "loading" | nil. В тестовом режиме "offline": играть можно, ничего не пишется.
function Profiles.status(player)
	local entry = entryOf(player)
	return entry and (entry.test and "offline" or entry.status)
end

-- Любое изменение профиля: fn(data) меняет данные и может вернуть результат.
-- Внутри fn нельзя ждать (task.wait, запросы): изменение должно быть мгновенным.
function Profiles.update(player, fn)
	local entry = entryOf(player)
	if not entry or not entry.data then
		return nil
	end
	local results = table.pack(fn(view(entry)))
	if entry.test then
		TestMode.refill(entry.test, os.time())
	end
	touched(player, entry)
	return table.unpack(results, 1, results.n)
end

-- Тестовый режим (Shared.TestMode): дальше игра работает с копией прогресса, настоящий не меняется.
-- fresh = true — копия с нуля. on = false — копия пропадает, снова настоящий прогресс.
-- Кому это можно, проверяет TestModeServer. false, если настоящий профиль ещё не загружен.
function Profiles.setTest(player, on, fresh)
	local entry = entries[player]
	if not entry or not entry.data or entry.busy or (entry.status ~= "ok" and entry.status ~= "offline") then
		return false
	end
	entry.test = on and TestMode.copy(entry.data, fresh, os.time()) or nil
	touched(player, entry)
	return true
end

function Profiles.addCurrency(player, currency, amount, _reason)
	return Profiles.update(player, function(data)
		return Schema.addCurrency(data, currency, amount)
	end)
end

-- true, если валюты хватило и она списана
function Profiles.spend(player, currency, amount, _reason)
	return Profiles.update(player, function(data)
		return Schema.spendCurrency(data, currency, amount)
	end) == true
end

-- true, если облик открыт впервые
function Profiles.unlock(player, kind, id)
	return Profiles.update(player, function(data)
		return Schema.unlock(data, kind, id)
	end) == true
end

function Profiles.isUnlocked(player, kind, id)
	local data = Profiles.get(player)
	return data ~= nil and Schema.isUnlocked(data, kind, id)
end

-- Итог матча: result "win" | "lose" | "draw" | "left", mode "bot" | "pvp".
-- Возвращает { firstOfDay, weekMatches } для наград дня и недели.
local closing = false -- сервер закрывается (BindToClose): уходы с этого момента — не выход из матча

-- Сервер закрывается: другие скрипты не считают отключение игроков выходом из матча.
function Profiles.isClosing()
	return closing
end

function Profiles.recordMatch(player, result, matchMode)
	-- Закрытие сервера — технический обрыв, не выход (отчёт dot 43). Отметка не зависит от того, успела ли
	-- финальная запись раньше обработчика ухода: при закрытии «вышел» не пишется никогда (отчёт dot 94).
	if result == "left" and closing then
		return nil
	end
	return Profiles.update(player, function(data)
		return Schema.recordMatch(data, result, matchMode, os.time())
	end)
end

-- Законченный матч с наградами (Ж1): статистика, печати, бесплатные награды пути — ровно один раз на матч.
-- matchId — номер матча на этом сервере; tutorial = учебный матч против бота.
-- info — цифры матча для статистики (З3, Shared.PlayerStats): режим, сложность бота, раса, класс, золото в казну,
-- лагеря, башни, уровень армии, длина матча. Пишутся тем же разом, что и награды, и так же только один раз.
-- Возвращает итог для карточки (его отдать игроку через Profiles.sendReward) или nil; в нём out.match — цифры матча.
function Profiles.finishMatch(player, result, matchMode, matchId, tutorial, info)
	local race = player:GetAttribute("Race")
	local key = JOB_ID .. ":" .. tostring(matchId)
	local now = os.time()
	local function apply(data)
		-- статистика целиком или в очередь повтора, награды ровно один раз (PlayerStats.finishMatch)
		return PlayerStats.finishMatch(data, result, matchMode, now, key, race or data.lastRace, tutorial, info, MatchRewards, warn)
	end
	-- настоящего профиля здесь нет: итог ждёт загрузки и уходит в ящик (карточки у грузящегося профиля не будет)
	local entry = entryOf(player)
	if entry and (not entry.data or entry.busy) then
		entry.waiting = entry.waiting or {}
		local known = false
		for _, item in ipairs(entry.waiting) do
			known = known or item.key == key
		end
		if not known and #entry.waiting < WAITING_MAX then
			table.insert(entry.waiting, { key = key, result = result, mode = matchMode, now = now, race = race,
				tutorial = tutorial, info = Schema.deepCopy(type(info) == "table" and info or {}) })
			unposted[entry] = true
			task.spawn(postWaiting, entry)
		elseif not known then
			warn(("Профиль %s так и не загружен, итог матча %s не сохранён"):format(entry.key, key))
		end
	end
	return Profiles.update(player, apply)
end

-- Показать игроку карточку наград матча. Карточка сразу пишет «Сохраняем…», а итог записи приходит
-- вторым сообщением { saveResult = true, saved = true | false }: «получено» значит «записано».
-- Ждёт записи (несколько секунд), поэтому зовите из своего потока (task.spawn).
-- У каждой карточки свой номер (out.card), и отметка записи несёт его же: поздняя отметка прошлой карточки
-- не меняет новую (отчёт dot 98).
local cardSeq = 0
function Profiles.sendReward(player, out)
	-- out.deferred: итог не посчитан из-за сбоя и ждёт следующего матча — показывать нечего
	if not out or out.deferred or player.Parent ~= Players then
		return
	end
	local entry = entries[player]
	out.note = entry and statusNote(entry) or nil
	out.later = entry ~= nil and entry.busy == true -- временная копия: награды внесём в настоящий профиль потом
	out.saving = entry ~= nil and entry.status == "ok" and not entry.test
	cardSeq += 1
	out.card = cardSeq
	RewardEvent:FireClient(player, out)
	if out.saving then
		local saved = Profiles.saveNow(player)
		if player.Parent == Players then
			RewardEvent:FireClient(player, { saveResult = true, saved = saved, card = out.card })
		end
	end
end

-- Перед переносом на другой сервер (комната матча, возврат в лобби): записать всё, что есть.
-- Метку сессии снимет выход игрока (PlayerRemoving), до тех пор новый сервер ждёт, а не забирает профиль.
-- Возвращает true, если у всех всё записано. false — у кого-то запись не прошла за 15 секунд: переносить всё
-- равно можно, его копия не пропадёт (выход игрока повторяет запись в фоне, retryRelease), а новый сервер
-- подождёт метку или, если не дождётся, догрузит профиль позже (reloadWhenFree).
function Profiles.saveBeforeMove(players)
	local pending, allOk = 0, true
	for _, p in ipairs(players) do
		local entry = entries[p]
		-- и запись, что уже идёт (dirty сброшен в её начале): её итог неизвестен, ждём и пишем ещё раз (отчёт dot 105)
		if entry and entry.data and entry.status == "ok" and (entry.dirty or entry.saving) then
			pending += 1
			task.spawn(function()
				if not saveEntry(p, entry, false) then
					allOk = false
				end
				pending -= 1
			end)
		elseif entry and unposted[entry] then
			pending += 1
			task.spawn(function()
				if not postWaiting(entry) then
					allOk = false
				end
				pending -= 1
			end)
		end
	end
	local deadline = os.clock() + 15
	while pending > 0 and os.clock() < deadline do
		task.wait(0.1)
	end
	return allOk and pending == 0
end

function Profiles.setLastRace(player, raceId)
	if type(raceId) ~= "string" then
		return
	end
	Profiles.update(player, function(data)
		data.lastRace = raceId
	end)
end

function Profiles.setLastClass(player, class)
	if type(class) ~= "string" then
		return
	end
	Profiles.update(player, function(data)
		data.lastClass = class
	end)
end

-- Сохранить сразу (после покупки). true, если записано.
function Profiles.saveNow(player)
	local entry = entries[player]
	if not entry or not entry.data then
		return false
	end
	return saveEntry(player, entry, false)
end

-- Для MarketplaceService.ProcessReceipt (Ж3): выдаёт покупку не больше одного раза.
-- grant(player, data, receiptInfo) меняет профиль и возвращает true, если товар известен.
-- Покупка считается выданной только после записи профиля; иначе Roblox повторит её позже.
function Profiles.processReceipt(receiptInfo, grant)
	local player = Players:GetPlayerByUserId(receiptInfo.PlayerId)
	if not player then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	Profiles.waitFor(player, 15)
	local entry = entries[player]
	local data = entry and entry.data -- оплаченное всегда идёт в настоящий прогресс, даже в тестовом режиме
	if not data or not entry or entry.status ~= "ok" then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local purchaseId = tostring(receiptInfo.PurchaseId)
	if not Schema.hasReceipt(data, purchaseId) then
		local ok, granted = pcall(grant, player, data, receiptInfo)
		if not ok or not granted then
			warn("Покупка не выдана: " .. tostring(granted))
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		Schema.addReceipt(data, purchaseId)
		touched(player, entry)
	end
	if Profiles.saveNow(player) then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	return Enum.ProductPurchaseDecision.NotProcessedYet
end

------------------------------------------------------------------
-- Подключения
------------------------------------------------------------------
Players.PlayerAdded:Connect(loadPlayer)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(loadPlayer, player)
end
Players.PlayerRemoving:Connect(releasePlayer)

-- Снимок по просьбе клиента: не чаще раза в 2 секунды (каждый собирает копию профиля, отчёт dot 106)
local snapshotAt = {}
SnapshotEvent.OnServerEvent:Connect(function(player)
	local now = os.clock()
	if now - (snapshotAt[player] or -10) < 2 then
		return
	end
	snapshotAt[player] = now
	local entry = entries[player]
	if entry then
		sendSnapshot(player, entry)
	end
end)

-- Настройки от клиента: только известные ключи, только годные значения, не чаще 20 раз за 10 секунд
local settingRate = {}
SettingEvent.OnServerEvent:Connect(function(player, key, value)
	local now = os.clock()
	local rate = settingRate[player]
	if not rate or now - rate.t > 10 then
		rate = { t = now, n = 0 }
		settingRate[player] = rate
	end
	rate.n += 1
	if rate.n > 20 or type(key) ~= "string" then
		return
	end
	local clean = Schema.cleanSetting(key, value)
	if clean == nil then
		return
	end
	Profiles.update(player, function(data)
		data.settings[key] = clean
	end)
end)
Players.PlayerRemoving:Connect(function(player)
	settingRate[player] = nil
	snapshotAt[player] = nil
end)

-- «Взять награду» с карточки итога: только следующая по очереди и только если хватает печатей
local claimAt = {}
local claimSeq = 0 -- номер ответа на «Взять»: клиент сверяет его со своим запросом
ClaimEvent.OnServerEvent:Connect(function(player, itemId, requestId)
	-- номер запроса клиента: возвращается в ответе, по нему клиент узнаёт ответ на свой запрос
	-- только целое 1…999999, иначе ответ без номера (отчёт dot 106)
	if type(requestId) ~= "number" or requestId % 1 ~= 0 or requestId < 1 or requestId > 999999 then
		requestId = nil
	end
	local now = os.clock()
	if now - (claimAt[player] or 0) < 0.5 or type(itemId) ~= "string" or #itemId > 40 then
		return
	end
	claimAt[player] = now
	local entry = entries[player]
	if not entry or not entry.data then
		return
	end
	local race = player:GetAttribute("Race")
	local ok, text = Profiles.update(player, function(data)
		return MatchRewards.claim(data, itemId, race or data.lastRace)
	end)
	-- печати потрачены: записываем сразу и только потом говорим «открыто».
	-- unsaved = true только когда запись в хранилище должна была пройти, но не прошла (в Studio без сохранения
	-- и «только для чтения» об этом уже говорит надпись note, это не «не записано»).
	local unsaved = false
	if ok and entry.status == "ok" and not entry.test then
		unsaved = not Profiles.saveNow(player)
	end
	claimSeq += 1
	RewardEvent:FireClient(player, {
		claim = true,
		claimId = claimSeq,
		request = requestId,
		item = itemId,
		ok = ok == true,
		unsaved = unsaved,
		text = text,
		summary = MatchRewards.summary(view(entry)),
	})
end)
Players.PlayerRemoving:Connect(function(player)
	claimAt[player] = nil
end)

-- Автосохранение: раз в минуту каждый профиль, вразбивку, чтобы не упираться в лимит запросов
task.spawn(function()
	while true do
		task.wait(AUTOSAVE_EVERY)
		local list = {}
		for player, entry in pairs(entries) do
			if entry.data and not entry.released then
				table.insert(list, { player, entry })
			end
		end
		local gap = #list > 0 and math.min(1, AUTOSAVE_EVERY / 2 / #list) or 0
		for _, pair in ipairs(list) do
			-- Метку сессии обновляем всегда, даже без изменений: иначе другой сервер сочтёт её брошенной
			task.spawn(saveEntry, pair[1], pair[2], false)
			task.wait(gap)
		end
	end
end)

-- Сервер закрывается: дописываем все профили. Roblox даёт на это до 30 секунд.
-- Закрытие сервера само по себе не считается выходом из матча (технический обрыв, отчёт dot 43).
-- Секунду ждём, чтобы обработчики выхода игроков, отключённых закрытием, успели внести своё до записи.
game:BindToClose(function()
	closing = true
	if mode == "offline" then
		return
	end
	task.wait(1)
	local pending = 0
	local all = {}
	for player, entry in pairs(entries) do
		all[entry] = player
	end
	for entry, player in pairs(releasing) do
		all[entry] = player -- ушедшие, чья запись ещё не прошла
	end
	for entry, player in pairs(all) do
		if entry.data and not entry.released then
			pending += 1
			task.spawn(function()
				saveEntry(player, entry, true)
				pending -= 1
			end)
		end
	end
	for entry in pairs(unposted) do -- итоги, которым не досталось настоящего профиля
		pending += 1
		task.spawn(function()
			postWaiting(entry)
			pending -= 1
		end)
	end
	local deadline = os.clock() + 25
	while pending > 0 and os.clock() < deadline do
		task.wait(0.1)
	end
end)

return Profiles
