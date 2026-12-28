-- LocalScript "Audio" -> StarterPlayerScripts
-- Музыка и звуки вокруг боя, номера и громкость — в Shared.SoundBank.
--   * музыка: тема выбранной расы в лобби и в первый ход, дорожка драфта, дорожка боя; плавные переходы,
--     при залпе Цитадели музыка приглушается
--   * шаги отрядов: один источник на линию, слышны две ближайшие линии
--   * выстрел башни (не чаще раза в секунду на место), цепь ворот, залп Цитадели
--   * интерфейс: покупка юнита, «армия готова» после ответа сервера, отсчёт 3-2-1, победа или поражение
-- Удары, стрелы, обвалы и гибель играет BattleFX по списку Config.Sounds. На правила боя этот скрипт не влияет.

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bank = require(Shared:WaitForChild("SoundBank"))
local SoundLoader = require(Shared:WaitForChild("SoundLoader"))
if not Bank.Enabled then
	return
end

local player = Players.LocalPlayer
local rng = Random.new()

local folder = Instance.new("Folder")
folder.Name = "GameAudio"
folder.Parent = SoundService

local musicGroup = Instance.new("SoundGroup")
musicGroup.Name = "Music"
musicGroup.Volume = 1
musicGroup.Parent = SoundService
local sfxGroup = Instance.new("SoundGroup")
sfxGroup.Name = "Effects"
sfxGroup.Parent = SoundService

------------------------------------------------------------------
-- Загрузка: какой вариант звука есть (ассет или встроенный файл)
------------------------------------------------------------------
-- Очередь общая с BattleFX (Shared.SoundLoader): кто не успел загрузиться, пробуется снова
local resolved = {} -- [имя] = SoundId, который можно играть
for name, entry in pairs(Bank.Sfx) do
	local list = {}
	local id = Bank.assetId(entry)
	if id then
		table.insert(list, id)
	end
	if entry.fallback then
		table.insert(list, entry.fallback)
	end
	resolved[name] = list[1] -- пока проверка идёт, пробуем основной
	SoundLoader.add(name, list, function(found)
		resolved[name] = found
	end, entry.rank)
end

local lastPlayed = setmetatable({}, { __mode = "k" }) -- ключом бывает модель зверя: убитых не держим в памяти

-- Звук в точке мира (pos) или «в ушах» (pos = nil)
local function play(name, pos, opts)
	opts = opts or {}
	local entry = Bank.Sfx[name]
	local id = resolved[name]
	if not entry or not id then
		return nil
	end
	local now = os.clock()
	local key = opts.key or name
	local gap = opts.gap or entry.gap or 0.05
	if lastPlayed[key] and now - lastPlayed[key] < gap then
		return nil
	end
	if pos and not Bank.audible(pos, opts.far or 300) then
		return nil
	end
	-- телефон: общий микшер (Shared.SoundBank.claim), важным сигналам оставлен резерв
	local slot = Bank.claim(math.min(opts.life or 8, 2), opts.important)
	if not slot then
		return nil
	end
	lastPlayed[key] = now
	local s = Bank.bind(slot, Instance.new("Sound"))
	s.SoundId = id
	s.Volume = entry.volume * (opts.volume or 1)
	s.PlaybackSpeed = (opts.pitch or 1) * (opts.steady and 1 or rng:NextNumber(0.95, 1.05))
	s.SoundGroup = sfxGroup
	local life = opts.life or 8
	if pos then
		local holder = Instance.new("Attachment")
		holder.WorldPosition = pos
		holder.Parent = workspace.Terrain
		s.RollOffMode = Enum.RollOffMode.InverseTapered
		s.RollOffMinDistance = opts.near or 20
		s.RollOffMaxDistance = opts.far or 300
		s.Parent = holder
		Debris:AddItem(holder, life)
	else
		s.Parent = folder
		Debris:AddItem(s, life)
	end
	s:Play()
	-- сигнал полезен только вовремя: не загрузился за entry.late секунд — не играем совсем
	if entry.late and not s.IsLoaded then
		task.delay(entry.late, function()
			if not s.IsLoaded then
				s:Destroy()
			end
		end)
	end
	return s
end

Bank.ui = function(name, pitch)
	play(name, nil, { steady = true, pitch = pitch })
end
-- extra: pitch, volume, life, important; fade — за сколько секунд до конца life звук плавно затихает
Bank.at = function(name, pos, extra)
	if typeof(pos) ~= "Vector3" then
		return
	end
	local opts = { near = 12, far = 160, life = 4 }
	for k, v in pairs(extra or {}) do
		opts[k] = v
	end
	local s = play(name, pos, opts)
	if s and opts.fade then
		task.delay(math.max(0, opts.life - opts.fade), function()
			if s.Parent then
				TweenService:Create(s, TweenInfo.new(opts.fade), { Volume = 0 }):Play()
			end
		end)
	end
	return s
end

------------------------------------------------------------------
-- Музыка
------------------------------------------------------------------
local tracks = {} -- [имя] = Sound
local currentTrack = nil
local duckUntil = 0
local duckTween = nil

local function trackSound(name)
	if tracks[name] then
		return tracks[name]
	end
	local entry = Bank.Music[name]
	local id = Bank.assetId(entry)
	if not id then
		return nil
	end
	local s = Instance.new("Sound")
	s.Name = "Music_" .. name
	s.SoundId = id
	s.Looped = true
	s.Volume = 0
	s.SoundGroup = musicGroup
	if entry.loop then
		s.PlaybackRegionsEnabled = true
		s.LoopRegion = entry.loop
	end
	s.Parent = folder
	tracks[name] = s
	return s
end

local function fadeTo(s, volume, time)
	TweenService:Create(s, TweenInfo.new(time, Enum.EasingStyle.Sine), { Volume = volume }):Play()
end

-- Тема босса на Арене: дорожка начинается вместе с выходом босса (BossThemeAt, часы сервера), с секунды entry.fight под неё
-- идёт бой, круг entry.loop повторяется до его конца. В бою она тише: слышно удары и предупреждения.
-- До выхода, пока едет платформа и говорит глашатай, звучит конец круга той же темы: он сам подводит к её началу
-- (просьба ilias 27.12: музыка босса с первой секунды показа, а не с ворот).
local function themeVolume(entry)
	return player:GetAttribute("BossFight") and entry.back or entry.volume
end
local function themePlace(entry)
	local at = player:GetAttribute("BossThemeAt")
	local t = at and workspace:GetServerTimeNow() - at or 0
	local began = player:GetAttribute("BossFight") and player:GetAttribute("BossFightAt")
	if began and (not at or began - at < entry.fight - 0.6) then -- показ пропустили или его не было: бой вступает с его начала
		t = entry.fight + workspace:GetServerTimeNow() - began
	end
	if t < 0 and entry.lead then -- у темы своё вступление
		return math.max(0, entry.from + math.max(t, -entry.lead))
	elseif t < 0 then
		return math.max(entry.loop.Min, entry.loop.Max + t)
	end
	t += entry.from
	local a, b = entry.loop.Min, entry.loop.Max
	return t < b and t or a + (t - a) % (b - a)
end
local setMusic, pickMusic
local function seekTheme(s, entry)
	if math.abs(s.TimePosition - themePlace(entry)) > 0.12 then
		s.TimePosition = themePlace(entry)
	end
	local left = (player:GetAttribute("BossThemeAt") or 0) - workspace:GetServerTimeNow()
	if left > 0 and not player:GetAttribute("BossFight") then -- вступление кончится в миг, когда откроются ворота
		task.delay(left, function()
			if tracks[currentTrack] == s then
				seekTheme(s, entry)
			end
		end)
	end
end

local waiting = {} -- [имя] = true: тема ещё качается
local function themeReady(name)
	local s = trackSound(name)
	if s and not s.IsLoaded and not waiting[name] then
		waiting[name] = true
		s.Loaded:Once(function()
			waiting[name] = nil
			setMusic(pickMusic())
		end)
	end
	return s ~= nil and s.IsLoaded
end

function setMusic(name)
	if not Bank.MusicEnabled then
		name = nil
	end
	if name == currentTrack then
		return
	end
	local entry = name and Bank.Music[name]
	local fade = entry and entry.fade or Bank.MusicFade or 1.5
	local old = currentTrack and tracks[currentTrack]
	if old then
		fadeTo(old, 0, fade)
		local token = old
		task.delay(fade + 0.1, function()
			if currentTrack == nil or tracks[currentTrack] ~= token then
				token:Pause()
			end
		end)
	end
	currentTrack = name
	local s = name and trackSound(name)
	if s then
		if entry.from then
			s:Play()
			s.TimePosition = entry.from -- музыка заставки каждый раз идёт с одного места, вместе со сценами
			if entry.loop then -- показ идёт по часам сервера: опоздавшая дорожка догоняет картинку
				seekTheme(s, entry)
			end
		elseif not s.IsPlaying then
			if s.IsPaused and s.TimePosition > 0 then
				s:Resume()
			else
				s:Play()
			end
		end
		fadeTo(s, entry.loop and themeVolume(entry) or entry.volume, fade)
	end
end

-- Залп Цитадели важнее музыки: на несколько секунд музыка тише
-- level и time: насколько и как долго (по умолчанию как для залпа Цитадели)
local function duck(level, time)
	time = time or Bank.DuckTime or 3
	level = level or Bank.DuckVolley or 0.3
	local untilT = os.clock() + time
	if untilT <= duckUntil and level >= musicGroup.Volume then
		return -- уже приглушено сильнее и дольше
	end
	duckUntil = math.max(duckUntil, untilT)
	if duckTween then
		duckTween:Cancel()
	end
	duckTween = TweenService:Create(musicGroup, TweenInfo.new(0.25), { Volume = math.min(level, musicGroup.Volume) })
	duckTween:Play()
	task.delay(time, function()
		if os.clock() >= duckUntil - 0.05 then
			duckTween = TweenService:Create(musicGroup, TweenInfo.new(1.2), { Volume = 1 })
			duckTween:Play()
		end
	end)
end

------------------------------------------------------------------
-- Состояние матча: какая музыка, отсчёт, «готов», итог
------------------------------------------------------------------
local state = nil
local timeLeft = 0
local lastTick = nil
local readyTurn = nil -- ход, в котором уже прозвучало «готов»
local resultMatch = nil -- матч, в котором уже прозвучал итог
local endedAt = nil

local function lobbyRace()
	local home = player:GetAttribute("HomeRace") -- в замке, своём или чужом, играет тема этого замка
	if home and Bank.Music[home] then
		return home
	end
	local race = player:GetAttribute("Race")
	if race and Bank.Music[race] then
		return race
	end
	return "Kingdom"
end

function pickMusic()
	local intro = player:GetAttribute("IntroMusic")
	if intro and Bank.Music[intro] then
		return intro -- заставка матча: трек сцены ставит MatchIntro.client.lua
	end
	local theme = player:GetAttribute("BossTheme")
	if theme and player:GetAttribute("InTrials") and Bank.assetId(Bank.Music[theme]) then
		-- своя музыка босса, с начала показа и до конца боя: ставит TrialBoss. Пока не скачалась — барабаны
		return themeReady(theme) and theme or "Boss"
	end
	if player:GetAttribute("BossMusic") and player:GetAttribute("InTrials") then
		return "Boss" -- бой на Арене: ставит TrialBoss с первого движения босса до конца боя
	end
	if not state or state.phase == "ended" or not state.turn then
		if endedAt and os.clock() - endedAt < 6 then
			return nil -- после итога несколько секунд тишины, чтобы победа или поражение прозвучали чисто
		end
		return lobbyRace()
	end
	if state.phase == "battle" then
		return "Battle"
	end
	if state.turn == 1 and state.myRace and Bank.Music[state.myRace] then
		return state.myRace -- первый ход: вход в свой замок под тему расы
	end
	return "Draft"
end

local remotes = ReplicatedStorage:WaitForChild("BattleRemotes")
local StateEvent = remotes:WaitForChild("State")
local FxEvent = remotes:WaitForChild("Fx")

StateEvent.OnClientEvent:Connect(function(s)
	if type(s) ~= "table" or s.notice then
		return -- одна заметка от сервера: состояние матча в ней не пришло (отчёт dot 434)
	end
	local prev = state
	state = s
	timeLeft = tonumber(s.timeLeft) or 0
	if s.phase ~= "prep" or (prev and prev.turn ~= s.turn) then
		lastTick = nil
	end
	-- «готов»: только когда сервер принял армию, один раз за ход
	if s.phase == "prep" and s.ready and s.turn then
		local key = tostring(s.matchId) .. ":" .. tostring(s.turn)
		if readyTurn ~= key then
			readyTurn = key
			if prev and prev.turn == s.turn and not prev.ready then
				play("Ready", nil, { steady = true })
			end
		end
	end
	-- итог: один раз за матч
	if s.result and s.matchId and resultMatch ~= s.matchId then
		resultMatch = s.matchId
		endedAt = os.clock()
		task.delay(6.2, function() -- после паузы на итог музыка возвращается, даже если сервер больше ничего не шлёт
			setMusic(pickMusic())
		end)
		if s.result == "win" then
			play("Victory", nil, { steady = true, life = 12, important = "top" })
		elseif s.result == "lose" then
			play("Defeat", nil, { steady = true, life = 8, important = "top" })
		end
	end
	setMusic(pickMusic())
end)

-- полная заставка началась: её музыка скачивается заранее, пока экран ещё чёрный
player:GetAttributeChangedSignal("MatchIntro"):Connect(function()
	if Bank.MusicEnabled and player:GetAttribute("MatchIntro") == "full" then
		for _, name in ipairs({ "IntroTense", "IntroDark", "IntroHero" }) do
			trackSound(name)
		end
	end
end)

-- герой встал на платформу арки: музыка её босса качается заранее, чтобы вступить с первой секунды показа
player:GetAttributeChangedSignal("BossNext"):Connect(function()
	local name = player:GetAttribute("BossNext")
	local s = Bank.MusicEnabled and name and Bank.Music[name] and trackSound(name)
	if s then
		task.spawn(pcall, ContentProvider.PreloadAsync, ContentProvider, { s })
	end
end)

for _, name in ipairs({ "Race", "HomeRace", "BossMusic", "BossTheme", "InTrials", "IntroMusic" }) do
	player:GetAttributeChangedSignal(name):Connect(function()
		setMusic(pickMusic())
	end)
end

-- показ кончился, начался бой: тема не прерывается, только уходит на фон
player:GetAttributeChangedSignal("BossFight"):Connect(function()
	local entry = currentTrack and Bank.Music[currentTrack]
	local s = currentTrack and tracks[currentTrack]
	if s and entry.loop and player:GetAttribute("BossFight") then
		if math.abs(s.TimePosition - themePlace(entry)) > 0.6 then -- показ пропустили: сразу туда, где вступает бой
			seekTheme(s, entry)
		end
		fadeTo(s, themeVolume(entry), 1.2)
	end
end)
-- за кругом в том же файле начинается тема другого босса: если движок не вернул дорожку на круг, возвращаем сами
task.spawn(function()
	while task.wait(0.25) do
		local entry = currentTrack and Bank.Music[currentTrack]
		local s = currentTrack and tracks[currentTrack]
		if s and entry.loop and s.IsLoaded and (s.TimePosition > entry.loop.Max + 0.05 or s.TimePosition < (entry.lead and 0 or entry.from) - 0.05) then
			s.TimePosition = themePlace(entry)
		end
	end
end)

------------------------------------------------------------------
-- События боя: башни, ворота, залп
------------------------------------------------------------------
local function cellKey(pos)
	return string.format("%d:%d", math.floor(pos.X / 60), math.floor(pos.Z / 60))
end

-- Залп Цитадели отличаем от выстрела балконной пушки: пушка шлёт тяжёлый выстрел и «stand» в ту же точку
-- одной пачкой, а у залпа радиус Config.LastStandRadius. Пушке — только выстрел и попадание (их играет BattleFX),
-- без залпа и без приглушения музыки.
local Config = require(Shared:WaitForChild("Config"))
local function isCannon(e, list)
	if Config.LastStandRadius and tonumber(e.radius) and math.abs(e.radius - Config.LastStandRadius) > 0.01 then
		return true
	end
	for _, o in ipairs(list) do
		if type(o) == "table" and o.k == "shot" and o.unit == nil and typeof(o.to) == "Vector3" and (o.to - e.pos).Magnitude < 1 then
			return true
		end
	end
	return false
end

local hornMatch, hornsPlayed = nil, {} -- какие Роги этого матча уже прозвучали; с новым матчем список пустеет
FxEvent.OnClientEvent:Connect(function(list)
	if type(list) ~= "table" then
		return
	end
	-- точки, куда в этой пачке бьёт пушка: её выстрел не озвучиваем как башенный
	local cannonTo = {}
	for _, e in ipairs(list) do
		if type(e) == "table" and e.k == "stand" and typeof(e.pos) == "Vector3"
			and (e.src == "cannon" or (e.src == nil and isCannon(e, list))) then
			table.insert(cannonTo, e.pos)
			e.cannon = true
		end
	end
	local function toCannon(pos)
		for _, p in ipairs(cannonTo) do
			if (p - pos).Magnitude < 1 then
				return true
			end
		end
		return false
	end
	for _, e in ipairs(list) do
		if type(e) == "table" then
			if e.k == "shot" and e.unit == nil and typeof(e.from) == "Vector3" then
				if e.src == "tower" or (e.src == nil and not (typeof(e.to) == "Vector3" and toCannon(e.to))) then
					-- выстрел башни: не больше одного акцента в секунду на одном месте и трёх в секунду всего
					local key = "Tower" .. cellKey(e.from)
					local now = os.clock()
					if not lastPlayed[key] or now - lastPlayed[key] >= 1 then
						local s = play("TowerShot", e.from, { gap = 0.33, life = 5 })
						if s then
							lastPlayed[key] = now
						end
					end
				end
			elseif e.k == "gate" and typeof(e.pos) == "Vector3" then
				-- единственный звук ворот: глухой удар в BattleFX выключен, чтобы ворота не звучали дважды
				play("GateChain", e.pos, { gap = 0.5, far = 400, life = 6 })
			elseif e.k == "horn" then
				-- Рог слышат обе стороны, каждый раз один раз (n — номер Рога в матче)
				local match = state and state.matchId
				if hornMatch ~= match then
					hornMatch = match
					table.clear(hornsPlayed)
				end
				local key = tostring(e.n)
				if not hornsPlayed[key] then
					-- у каждой стороны свой ключ: два Рога подряд звучат оба. Музыка тише и Рог считается
					-- сыгранным, только если звук правда пошёл
					if play("Horn", nil, { steady = true, life = 5, important = "top", key = "HornSide" .. tostring(e.side) }) then
						hornsPlayed[key] = true
						duck(Bank.HornDuck, Bank.HornDuckTime)
					end
				end
			elseif e.k == "stand" and typeof(e.pos) == "Vector3" and not e.cannon then
				if play("Volley", e.pos, { gap = 1, near = 60, far = 900, life = 7, steady = true, important = true }) then
					duck() -- музыка тише, только если залп правда зазвучал
				end
			end
		end
	end
end)

------------------------------------------------------------------
-- Шаги: на каждой линии один источник у отряда, который движется; слышно две ближайшие линии
------------------------------------------------------------------
local STEP_OF = { Spear = "StepSpear", Cavalry = "StepCavalry", Archer = "StepArcher", Siege = "StepSiege" }
local HEAR = 160 -- дальше этого шаги не слышны
local lastPos = {} -- [модель] = позиция на прошлой проверке
local emitters = {} -- [линия] = { holder, loop = Sound, loopName, nextStep }

local function emitter(lane)
	local em = emitters[lane]
	if not em then
		local holder = Instance.new("Attachment")
		holder.Name = "Steps" .. tostring(lane)
		holder.Parent = workspace.Terrain
		em = { holder = holder }
		emitters[lane] = em
	end
	return em
end

local function stopLoop(em)
	if em.loop then
		local s = em.loop
		em.loop, em.loopName = nil, nil
		-- место в микшере держится до конца короткого затухания: звук ещё слышен
		fadeTo(s, 0, 0.2)
		Debris:AddItem(s, 0.22)
	end
end

local function silenceAll()
	for _, em in pairs(emitters) do
		stopLoop(em)
	end
end

local CHECK = 0.25
local acc = 0
RunService.Heartbeat:Connect(function(dt)
	-- отсчёт последних трёх секунд драфта, пока армия не подтверждена
	if state and state.phase == "prep" then
		timeLeft = math.max(0, timeLeft - dt)
		local sec = math.ceil(timeLeft)
		if not state.ready and sec >= 1 and sec <= 3 and timeLeft > 0 and lastTick ~= sec then
			lastTick = sec
			play("Tick", nil, { steady = true, pitch = sec == 1 and 1.25 or 1 })
		end
	end

	acc += dt
	if acc < CHECK then
		return
	end
	local step = acc
	acc = 0

	local arena = workspace:FindFirstChild("Arena")
	local cam = workspace.CurrentCamera
	if not arena or not cam or not state or state.phase ~= "battle" then
		table.clear(lastPos)
		silenceAll()
		return
	end
	local camPos = cam.CFrame.Position
	-- по линиям: сколько движется бойцов каждого класса и где они
	local lanes = {}
	local seen = {}
	for _, model in ipairs(arena:GetChildren()) do
		local root = model:IsA("Model") and model.PrimaryPart
		local cls = root and model:GetAttribute("Cls")
		if root and cls and STEP_OF[cls] then
			seen[model] = true
			local p = root.Position
			local before = lastPos[model]
			lastPos[model] = p
			if before and (p - before).Magnitude / step > 2 then
				local lane = model:GetAttribute("Lane") or 0
				local L = lanes[lane]
				if not L then
					L = { count = {}, sum = Vector3.zero, n = 0 }
					lanes[lane] = L
				end
				L.count[cls] = (L.count[cls] or 0) + 1
				L.sum += p
				L.n += 1
			end
		end
	end
	for model in pairs(lastPos) do
		if not seen[model] then
			lastPos[model] = nil
		end
	end
	-- две ближайшие к камере линии, где кто-то идёт
	local order = {}
	for lane, L in pairs(lanes) do
		L.center = L.sum / L.n
		L.dist = (L.center - camPos).Magnitude
		if L.dist < HEAR then
			table.insert(order, lane)
		end
	end
	table.sort(order, function(a, b)
		return lanes[a].dist < lanes[b].dist
	end)
	local active = {}
	for i = 1, math.min(2, #order) do
		active[order[i]] = true
	end
	local now = os.clock()
	for lane, em in pairs(emitters) do
		if not active[lane] then
			stopLoop(em)
		end
	end
	for lane in pairs(active) do
		local L = lanes[lane]
		-- звучит класс, которого больше всего (при равенстве — более тяжёлый)
		local best, bestN = nil, 0
		for _, cls in ipairs({ "Siege", "Cavalry", "Spear", "Archer" }) do
			if (L.count[cls] or 0) > bestN then
				best, bestN = cls, L.count[cls]
			end
		end
		local name = STEP_OF[best]
		local entry = Bank.Sfx[name]
		local id = resolved[name]
		local em = emitter(lane)
		em.holder.WorldPosition = L.center
		if em.loopName ~= name then
			stopLoop(em)
		end
		if id and entry then
			if entry.loop then
				local slot = not em.loop and Bank.claim(1) -- петля держит место, пока звучит
				if slot then
					local s = Bank.bind(slot, Instance.new("Sound"))
					s.SoundId = id
					s.Looped = true
					s.Volume = 0
					s.SoundGroup = sfxGroup
					s.RollOffMode = Enum.RollOffMode.InverseTapered
					s.RollOffMinDistance = 20
					s.RollOffMaxDistance = HEAR
					s.PlaybackSpeed = rng:NextNumber(0.95, 1.05)
					s.Parent = em.holder
					s:Play()
					fadeTo(s, entry.volume, 0.4)
					em.loop, em.loopName = s, name
				end
			elseif not entry.loop and (not em.nextStep or now >= em.nextStep) then
				em.nextStep = now + (entry.every or 0.5) * rng:NextNumber(0.9, 1.1)
				local slot = Bank.claim(0.4)
				local s = slot and Bank.bind(slot, Instance.new("Sound"))
				if not s then
					continue
				end
				s.SoundId = id
				s.Volume = entry.volume * math.min(1.5, 0.8 + bestN * 0.1)
				s.PlaybackSpeed = rng:NextNumber(0.9, 1.1)
				s.SoundGroup = sfxGroup
				s.RollOffMode = Enum.RollOffMode.InverseTapered
				s.RollOffMinDistance = 20
				s.RollOffMaxDistance = HEAR
				s.Parent = em.holder
				s:Play()
				Debris:AddItem(s, 2)
			end
		end
	end
end)

------------------------------------------------------------------
-- Герой, казна, награды и кнопки
------------------------------------------------------------------

-- Удар посоха мага звучит своим звуком вместо меча (HeroCombat спрашивает Bank.staffHit)
local function rangedHero(p)
	if typeof(p) ~= "Instance" or not p:IsA("Player") then
		return false
	end
	local HC = Config.HeroClasses
	if p:GetAttribute("InTrials") then
		return false -- на Арене у всех оружие ближнего боя
	end
	local c = p:GetAttribute("HeroClass")
	local cls = HC and c and c ~= "order" and HC[c]
	return cls and cls.weapon and cls.weapon.ranged and true or false
end
Bank.staffHit = function(data)
	if type(data) ~= "table" or not rangedHero(data.attacker) or typeof(data.position) ~= "Vector3" then
		return false
	end
	local big = (data.power or 1) >= 1.5 -- третий удар серии ниже и громче
	play("StaffHit", data.position, { near = 14, far = 140, life = 1, pitch = big and 0.8 or 1, volume = big and 1.3 or 1 })
	return true
end

-- Сообщения героя: подобранное золото, «мало маны»
task.spawn(function()
	local heroRemotes = ReplicatedStorage:WaitForChild("HeroRemotes", 60)
	local hit = heroRemotes and heroRemotes:WaitForChild("Hit", 30)
	if not hit then
		return
	end
	hit.OnClientEvent:Connect(function(data)
		if type(data) ~= "table" then
			return
		end
		if data.shop == "ok" then
			play("ShopBuy", nil, { steady = true, life = 3 }) -- сервер принял покупку в лавке гоблина
		elseif data.shop == "no" then
			play("ShopDenied", nil, { steady = true, life = 3 })
		elseif (type(data.gold) == "number" and data.gold > 0) or (type(data.shards) == "number" and data.shards > 0) then
			-- pickup: подобрал с земли (золото или одни куски реликвии); иначе награда за кэмп — свой звон
			local onlyShards = not (type(data.gold) == "number" and data.gold > 0)
			play(data.pickup and "GoldPickup" or "CampReward", nil, { steady = true, life = 3, pitch = onlyShards and 1.3 or 1 })
		elseif type(data.note) == "string" and (string.find(data.note, "мало маны", 1, true) or string.find(data.note, "мало душ", 1, true)) then
			play("ManaEmpty", nil, { steady = true, life = 3 })
		end
	end)
end)

-- Сдача в казну: карман тает сам, пока герой на своей базе (атрибут Depositing).
-- Сданное копится и звенит пачкой раз в 0,45 с: мало — пара монет, много — горсть, громче с суммой
local lastPocket = player:GetAttribute("Pocket") or 0
local depositAcc = 0
local depositFlush = false
player:GetAttributeChangedSignal("Pocket"):Connect(function()
	local now = player:GetAttribute("Pocket") or 0
	local side = player:GetAttribute("MatchSide") -- вышел из матча: карман обнулён, а не сдан (отчёт dot 434)
	if now < lastPocket and side and player:GetAttribute("Depositing") then
		depositAcc += lastPocket - now
		if not depositFlush then
			depositFlush = true
			task.delay(0.45, function()
				depositFlush = false
				local amount = depositAcc
				depositAcc = 0
				if amount > 0 and player:GetAttribute("MatchSide") == side then
					local big = amount >= (Bank.DepositBigAt or 15)
					play(big and "DepositBig" or "Deposit", nil, {
						steady = true,
						life = 3,
						volume = math.clamp(0.8 + amount / 40, 0.8, 1.3),
					})
				end
			end)
		end
	end
	lastPocket = now
end)

-- Крышка сундука: открылась, когда золото пошло в казну, закрылась, когда кончилось
player:GetAttributeChangedSignal("Depositing"):Connect(function()
	play(player:GetAttribute("Depositing") and "TreasuryOpen" or "TreasuryClose", nil, { steady = true, life = 3 })
end)

-- Зелье выпито: сервер начал паузу до следующего. По числу флаконов судить нельзя: они пропадают и при выходе из матча,
-- и при продаже (отчёт dot 434)
player:GetAttributeChangedSignal("PotionReadyAt"):Connect(function()
	if (player:GetAttribute("PotionReadyAt") or 0) > workspace:GetServerTimeNow() then
		play("Potion", nil, { steady = true, life = 3 })
	end
end)

-- Армия выросла на уровень (праздник рисует GameFX, звук — здесь)
local armyMatch, armyLevel = nil, nil
local treasuryReady = nil -- хватало ли в казне на следующий уровень в прошлом обновлении
StateEvent.OnClientEvent:Connect(function(s)
	if type(s) ~= "table" or s.notice then
		return -- одна заметка от сервера: состояние матча в ней не пришло (отчёт dot 434)
	end
	local level = type(s.army) == "table" and s.army.level or nil
	local a = type(s.army) == "table" and s.army or nil
	local ready = a and type(a.treasury) == "number" and type(a.nextPrice) == "number" and a.treasury >= a.nextPrice or false
	if s.matchId ~= armyMatch or s.phase == "ended" then
		armyMatch, armyLevel, treasuryReady = s.matchId, level, ready
		return
	end
	-- казна набрала на новый уровень армии: звенит колокольчик, пока игрок ещё у сундука
	if ready and treasuryReady == false then
		play("TreasuryFull", nil, { steady = true, life = 3, important = true })
	end
	treasuryReady = ready
	if type(level) == "number" then
		if armyLevel and level > armyLevel then
			play("ArmyUp", nil, { steady = true, life = 4, important = true })
		end
		armyLevel = level
	end
end)

-- Смерть и возрождение своего героя, перенос на базу (герой сдвинулся сразу на много шагов)
local diedAt = nil
local function watchCharacter(character)
	local hum = character:WaitForChild("Humanoid", 10)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if diedAt and player:GetAttribute("MatchSide") then
		diedAt = nil
		task.delay(0.3, play, "HeroRespawn", nil, { steady = true, life = 4 })
	end
	diedAt = nil
	if hum then
		hum.Died:Connect(function()
			diedAt = os.clock()
			play("HeroDeath", nil, { steady = true, life = 4, important = "top" })
		end)
	end
	if root then
		local last = root.Position
		local conn
		conn = RunService.Heartbeat:Connect(function()
			if not root.Parent then
				conn:Disconnect()
				return
			end
			local p = root.Position
			if (p - last).Magnitude > 60 and not diedAt then
				play("Teleport", nil, { steady = true, life = 3 })
			end
			last = p
		end)
	end
end
player.CharacterAdded:Connect(watchCharacter)
if player.Character then
	task.spawn(watchCharacter, player.Character)
end

-- Карточка наград после матча и печати
task.spawn(function()
	local profileRemotes = ReplicatedStorage:WaitForChild("ProfileRemotes", 60)
	local reward = profileRemotes and profileRemotes:WaitForChild("MatchReward", 30)
	if not reward then
		return
	end
	reward.OnClientEvent:Connect(function(out)
		if type(out) ~= "table" then
			return
		end
		if out.claim then
			if out.ok then
				play("Seal", nil, { steady = true, life = 3 })
			end
			return
		end
		if out.result == "left" or out.saveResult then
			return -- saveResult — отметка о записи той же карточки, второй раз она не звучит
		end
		-- уже нажали «Ещё раз»: звуки прошлой награды в новый матч не лезут
		local function stale()
			local newest = player:GetAttribute("MatchId")
			return out.matchId and newest and out.matchId ~= newest
		end
		-- после победы или поражения, чтобы не наложиться на них
		task.delay(2.5, function()
			if stale() then
				return
			end
			play("RewardCard", nil, { steady = true, life = 3, important = true })
			if type(out.seals) == "number" and out.seals > 0 then
				task.delay(0.5, function()
					if not stale() then
						play("Seal", nil, { steady = true, life = 3 })
					end
				end)
			end
		end)
	end)
end)

-- Кнопки интерфейса: тихий щелчок на любую. Джойстик и прыжок Roblox (TouchGui) и слой GameFX не трогаем
local SKIP_GUI = { TouchGui = true, GameFX = true, BubbleChat = true, Chat = true, Freecam = true }
local hooked = setmetatable({}, { __mode = "k" })
local playerGui = player:WaitForChild("PlayerGui")
local function hookButton(b)
	if hooked[b] or not b:IsA("GuiButton") then
		return
	end
	local screen = b:FindFirstAncestorWhichIsA("LayerCollector")
	if screen and SKIP_GUI[screen.Name] then
		return
	end
	hooked[b] = true
	b.Activated:Connect(function()
		play("Click", nil, { steady = true, life = 1 })
	end)
end
for _, d in ipairs(playerGui:GetDescendants()) do
	hookButton(d)
end
playerGui.DescendantAdded:Connect(function(d)
	if d:IsA("GuiButton") then
		task.defer(hookButton, d) -- имя окна и родитель доезжают на следующем шаге
	end
end)

-- Предупреждения об опасности. У крупных зверей, волков и зон лагеря свои лимиты в секунду, чтобы стая
-- не заглушила удар голема. Дальше радиуса слышимости play вернёт nil, и лимит не тратится.
local warned = { beast = {}, wolf = {}, zone = {}, collapse = {} } -- когда звучали сигналы за последнюю секунду
local WARN_MAX = { beast = 2, wolf = 1, zone = 2, collapse = 1 } -- у обвала своё место: лужи его не вытеснят
local function warnSound(kind, name, pos, opts)
	local list = warned[kind]
	local now = os.clock()
	for i = #list, 1, -1 do
		if now - list[i] > 1 then
			table.remove(list, i)
		end
	end
	if #list < WARN_MAX[kind] and play(name, pos, opts) then
		table.insert(list, now)
	end
end

local function growl(model, wolf)
	warnSound(wolf and "wolf" or "beast", "BeastWindup", model:GetPivot().Position, {
		key = model, near = 10, far = 55, life = 3, important = not wolf, -- опасный удар крупного зверя — важный
		volume = wolf and 0.7 or 1, pitch = wolf and 1.25 or 0.9,
	})
end

-- Лужа или обвал. Метка с Warn стоит, только пока опасность впереди: перед ударом сервер её убирает,
-- поэтому сигнал уместен всё время, пока метка в мире.
local function warnZone(d)
	local warn = d:IsDescendantOf(workspace) and d:GetAttribute("Warn")
	if type(warn) ~= "string" or not Bank.Sfx[warn] then
		return false
	end
	local collapse = warn == "WarnCollapse" -- самый сильный удар лагеря: его сигнал не отклоняется никогда
	warnSound(collapse and "collapse" or "zone", warn, d.Position,
		{ near = 15, far = 60, life = 3, important = collapse and "top" or true, steady = true })
	return true
end

-- Лагеря: замах — красный контур (Highlight «Windup»), лужа и обвал — метка с атрибутом Warn
task.spawn(function()
	local creeps = workspace:WaitForChild("Creeps", 60)
	if not creeps then
		return
	end
	local function onAdded(d)
		if d.Name == "Windup" and d:IsA("Highlight") then
			local model = d.Parent
			if model and model:IsA("Model") then
				local name = model.Name
				growl(model, string.find(string.lower(name), "wolf", 1, true) ~= nil or string.find(name, "Волк", 1, true) ~= nil
					or string.find(name, "волк", 1, true) ~= nil or string.find(name, "Вожак", 1, true) ~= nil)
			end
		elseif d.Name == "Telegraph" and d:IsA("BasePart") then
			task.defer(function() -- атрибут сервер ставит сразу после появления метки
				if warnZone(d) or not d.Parent then
					return
				end
				-- атрибут может прийти позже самой метки; у обычных ударов его нет совсем, поэтому ждём недолго
				local conn
				conn = d:GetAttributeChangedSignal("Warn"):Connect(function()
					if warnZone(d) then
						conn:Disconnect()
					end
				end)
				task.delay(3, conn.Disconnect, conn)
			end)
		end
	end
	creeps.DescendantAdded:Connect(onAdded)
	for _, d in ipairs(creeps:GetDescendants()) do -- что появилось раньше, чем скрипт начал слушать
		onAdded(d)
	end
end)

-- Сферы лагеря: сигнал при появлении, пока они бледные и не ранят (все сферы кэмпа — один звук)
local function watchHazards(folder)
	local function onAdded(d)
		if d.Name == "Orb" and d:IsA("BasePart") and d.Transparency > 0.5 then -- яркая сфера уже ранит: предупреждать поздно
			warnSound("zone", "WarnOrbs", d.Position, { near = 15, far = 60, life = 3, important = true, steady = true })
		end
	end
	folder.ChildAdded:Connect(onAdded)
	for _, d in ipairs(folder:GetChildren()) do -- папка могла прийти уже со сферами
		onAdded(d)
	end
end
workspace.ChildAdded:Connect(function(c)
	if c.Name == "CampHazards" then
		watchHazards(c)
	end
end)
if workspace:FindFirstChild("CampHazards") then
	watchHazards(workspace.CampHazards)
end

-- Арена гладиаторов: замах существа сервер отмечает атрибутом WindupAt
task.spawn(function()
	local trials = workspace:WaitForChild("TrialCorridors", 60)
	if not trials then
		return
	end
	local function watch(model)
		if not model:IsA("Model") then
			return
		end
		model:GetAttributeChangedSignal("WindupAt"):Connect(function()
			if model:GetAttribute("WindupAt") then
				growl(model, model:GetAttribute("Look") == "wolf")
			end
		end)
	end
	for _, d in ipairs(trials:GetDescendants()) do
		watch(d)
	end
	trials.DescendantAdded:Connect(watch)
end)

-- Музыка лобби с первого кадра
setMusic(pickMusic())
