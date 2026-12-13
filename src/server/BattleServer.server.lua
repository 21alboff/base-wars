-- Script "BattleServer" -> ServerScriptService
-- Бой «база на базу»: до 7 ходов, карта с тремя линиями, на каждой линии пара внешних башен, пара привратных и ворота.
-- Вся логика боя лежит в Shared.BattleSim, здесь только графика, ходы и связь с клиентом.
-- Один игрок играет против бота, два игрока — друг против друга. Арена одна на сервер.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Sim = require(Shared:WaitForChild("BattleSim")).new(Config)
local Races = require(Shared:WaitForChild("Races"))
local Visuals = require(script.Parent:WaitForChild("Visuals"))

------------------------------------------------------------------
-- Remote-события
------------------------------------------------------------------
local remotes = Instance.new("Folder")
remotes.Name = "BattleRemotes"
remotes.Parent = ReplicatedStorage

local function makeRemote(name)
	local r = Instance.new("RemoteEvent")
	r.Name = name
	r.Parent = remotes
	return r
end

local StateEvent = makeRemote("State") -- сервер -> клиент: состояние матча
local DraftEvent = makeRemote("Draft") -- клиент -> сервер: армия на ход
local NewMatchEvent = makeRemote("NewMatch") -- клиент -> сервер: начать матч
local FxEvent = makeRemote("Fx") -- сервер -> клиент: пачка эффектов боя за шаг симуляции
local ChooseRaceEvent = makeRemote("ChooseRace") -- клиент -> сервер: выбранная раса (id из Shared.Races)

------------------------------------------------------------------
-- Мир и арена
------------------------------------------------------------------
local Geo = Visuals.Geo
local SIDE_COLORS = Visuals.TeamColors
local SIM_DT = 0.1
local MOVE_TWEEN = TweenInfo.new(SIM_DT, Enum.EasingStyle.Linear)
local GATE_TWEEN = TweenInfo.new(3.5, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)

local arena = nil -- всё, что живёт один матч: постройки боя, створки ворот, юниты
local gates = { {}, {} }
local currentMatch = nil

-- Мир (рельеф, природа, замки) строится один раз при запуске сервера
local worldReady = false
local worldError = nil
task.spawn(function()
	local ok, err = pcall(Visuals.buildWorld)
	if ok then
		worldReady = true
	else
		worldError = tostring(err)
		warn("Не удалось построить мир: " .. worldError)
	end
end)

local function clearArena()
	if arena then
		arena:Destroy()
		arena = nil
	end
	gates = { {}, {} }
end

local function resetArena()
	clearArena()
	arena = Instance.new("Folder")
	arena.Name = "Arena"
	arena.Parent = workspace
	gates = Visuals.buildGates(arena)
end

------------------------------------------------------------------
-- Графика сущностей (модели собирает Visuals)
------------------------------------------------------------------
local function makeHealthBar(part, height, labelText)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(70, 22)
	gui.StudsOffset = Vector3.new(0, height, 0)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 260
	gui.Parent = part

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(1, 0, 0, 14)
	label.Text = labelText
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.3
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Parent = gui

	local bg = Instance.new("Frame")
	bg.Size = UDim2.new(1, 0, 0, 6)
	bg.Position = UDim2.new(0, 0, 1, -6)
	bg.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
	bg.BorderSizePixel = 0
	bg.Parent = gui

	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(80, 220, 90)
	fill.BorderSizePixel = 0
	fill.Parent = bg

	return fill
end

local function partCFrame(e)
	-- покачивание на ходу, шаг и удары рисует клиент (BattleFX), сервер двигает только корень модели
	local y = Geo.walkHeight(e.x, e.z) + e.size[2] / 2
	local pos = Vector3.new(e.x, y, e.z)
	return CFrame.lookAt(pos, pos + Vector3.new(e.fx, 0, e.fz))
end

-- Эффекты боя (выстрелы, удары, обвалы, звуки) рисует каждый клиент у себя. Сервер копит события
-- за шаг симуляции и отправляет их одной пачкой: так сеть не дёргается на каждый удар.
local fxQueue = {}
local FX_LIMIT = 120 -- больше за один шаг не шлём: лишнее всё равно не разглядеть

-- Событие — словарь с полем k (вид эффекта). Словарь, а не массив: модель, которая ещё не доехала
-- до клиента, придёт как nil, и в массиве это сдвинуло бы остальные поля.
local function fx(event)
	if #fxQueue < FX_LIMIT then
		table.insert(fxQueue, event)
	end
end

local function flushFx()
	if #fxQueue > 0 then
		FxEvent:FireAllClients(fxQueue)
		fxQueue = {}
	end
end

local function onSpawn(e)
	local labelText
	if e.kind == "building" then
		e.part, e.model = Visuals.buildBuilding(e, arena)
		labelText = e.name
	else
		e.lastX, e.lastZ = e.x, e.z
		e.part, e.model = Visuals.buildUnit(e, partCFrame(e), arena)
		labelText = Config.Classes[e.class].short .. " " .. Config.Ranks[e.rank].roman
		if e.isMilitia then
			labelText = "Ополч."
		end
	end
	e.bar = makeHealthBar(e.part, e.size[2] / 2 + 2, labelText)
end

local function onKill(e)
	if e.kind == "building" then
		if e.part then
			-- обвал: клиент рисует обломки и пыль на месте постройки
			local ground = e.part.Position - Vector3.new(0, e.size[2] / 2, 0)
			fx({ k = "boom", pos = ground, size = Vector3.new(e.size[1], e.size[2], e.size[3]), big = e.btype == "Citadel" })
		end
		if e.model then
			e.model:Destroy()
		end
	elseif e.model and e.hp > 0 then
		e.model:Destroy() -- бой окончен: выжившие уходят с поля без падения
	elseif e.model then
		-- юнит падает: клиент заваливает тело, сервер убирает модель чуть позже
		fx({ k = "die", unit = e.model, cls = e.class })
		local gui = e.part and e.part:FindFirstChildOfClass("BillboardGui")
		if gui then
			gui:Destroy()
		end
		Debris:AddItem(e.model, 1.1)
	end
	e.model = nil
	e.part = nil
	e.bar = nil
	-- На месте башни или казармы остаются руины
	if e.kind == "building" and e.btype ~= "Citadel" and arena then
		Visuals.buildRubble(e, arena)
	end
end

-- Обе башни линии пали: створка ворот этой линии уходит вверх
local function onGateOpen(side, lane)
	local gate = gates[side] and gates[side][lane]
	if gate and gate.root and gate.root.Parent then
		TweenService:Create(gate.root, GATE_TWEEN, { CFrame = gate.open }):Play()
		fx({ k = "gate", pos = gate.closed.Position, time = GATE_TWEEN.Time })
	end
end

-- Выстрел: клиент рисует полёт по дуге. Стрелки пускают стрелу, осадные машины и башни бросают ядро.
local function onShot(a, b)
	if not (a.part and b.part) then
		return
	end
	local p1 = a.part.Position + Vector3.new(0, a.size[2] * 0.25, 0)
	local p2 = b.part.Position
	if (p2 - p1).Magnitude < 0.5 then
		return
	end
	local heavy = a.kind == "building" or a.class == "Siege"
	fx({ k = "shot", from = p1, to = p2, heavy = heavy, unit = a.kind ~= "building" and a.model or nil,
		target = b.kind ~= "building" and b.model or nil })
end

-- Любой удар. Ближний бой: атакующий делает выпад, цель отшатывается. Выстрелы приходят через onShot.
local function onHit(a, b)
	if a.kind ~= "building" and (a.range or 0) <= 6 and a.model and b.part then
		fx({ k = "hit", unit = a.model, target = b.kind ~= "building" and b.model or nil, pos = b.part.Position, cls = a.class })
	end
end

local function onLastStand(citadel)
	if citadel.part then
		fx({ k = "stand", pos = citadel.part.Position - Vector3.new(0, citadel.size[2] / 2, 0), radius = Config.LastStandRadius })
	end
end

local function syncVisuals(m)
	for _, u in ipairs(m.units) do
		if u.hp > 0 and u.part then
			-- Плавно доводим модель до новой точки за один шаг симуляции
			TweenService:Create(u.part, MOVE_TWEEN, { CFrame = partCFrame(u) }):Play()
		end
	end
	for _, list in ipairs({ m.units, m.buildings }) do
		for _, e in ipairs(list) do
			if e.hp > 0 and e.bar then
				e.bar.Size = UDim2.fromScale(math.clamp(e.hp / e.maxHp, 0, 1), 1)
			end
		end
	end
end

------------------------------------------------------------------
-- Матч
------------------------------------------------------------------
local function towerState(m, side)
	local t = {}
	for lane = 1, 3 do
		t[lane] = Sim.towerFraction(m, side, lane)
	end
	return t
end

-- Состояние уходит каждому игроку со своей точки зрения: «моё» и «вражеское».
local function sendState(m)
	local timeLeft = 0
	if m.phase == "prep" and m.deadline then
		timeLeft = math.max(0, m.deadline - os.clock())
	end
	for side = 1, 2 do
		local player = m.players[side]
		if player then
			local enemy = 3 - side
			local myHp, myMax = Sim.buildingHp(m, side)
			local enHp, enMax = Sim.buildingHp(m, enemy)
			local result = nil
			if m.winner then
				result = (m.winner == 0 and "draw") or (m.winner == side and "win") or "lose"
			end
			StateEvent:FireClient(player, {
				phase = m.phase,
				side = side,
				myRace = m.races[side],
				enemyRace = m.races[enemy],
				vsBot = m.players[enemy] == nil,
				ready = m.drafts[side] ~= nil,
				enemyReady = m.drafts[enemy] ~= nil,
				turn = m.turn,
				maxTurns = Config.MaxTurns,
				gold = m.gold[side],
				timeLeft = timeLeft,
				enemyLastArmy = m.lastArmy[enemy],
				message = m.messages[side],
				myHp = myHp,
				myMaxHp = myMax,
				enemyHp = enHp,
				enemyMaxHp = enMax,
				myTowers = towerState(m, side),
				enemyTowers = towerState(m, enemy),
				result = result,
			})
		end
	end
end

local function setMessage(m, text)
	m.messages = { text, text }
end

-- В начале хода каждый игрок появляется на крыше своей Цитадели, у стола с картой.
local function teleportToRoof(m, side)
	local player = m.players[side]
	local character = player and player.Character
	if character and character.PrimaryPart then
		character:PivotTo(Visuals.roofSpawn(side))
	end
end

-- Пока игрок не подтвердил армию, с крыши уйти нельзя. Основной барьер держит клиент,
-- а сервер подстраховывает: если игрок всё же оказался за краем, возвращает его к столу.
local function leashToRoof(m)
	for side = 1, 2 do
		local player = m.players[side]
		local character = player and player.Character
		local rootPart = character and character.PrimaryPart
		if rootPart and not m.drafts[side] then
			local center, half = Visuals.roofBounds(side)
			local d = rootPart.Position - center
			if math.abs(d.X) > half + 2 or math.abs(d.Z) > half + 2 or d.Y < -4 then
				character:PivotTo(Visuals.roofSpawn(side))
			end
		end
	end
end

local function allReady(m)
	for side = 1, 2 do
		if m.players[side] and not m.drafts[side] then
			return false
		end
	end
	return true
end

local function runBattle(m, armies)
	fxQueue = {}
	Sim.startBattle(m, armies)
	local elapsed = 0
	while elapsed < Config.BattleTime and not m.aborted do
		local done = Sim.step(m, SIM_DT)
		syncVisuals(m)
		flushFx()
		if done then
			break
		end
		task.wait(SIM_DT)
		elapsed += SIM_DT
	end
	Sim.endBattle(m)
	flushFx()
end

local function turnSummary(m, side)
	local enemy = 3 - side
	local parts = {}
	for lane = 1, 3 do
		local w = m.laneWinner[lane]
		local who = "ничья"
		if w == side then
			who = "вы"
		elseif w == enemy then
			who = "враг"
		end
		table.insert(parts, Config.LaneNames[lane] .. ": " .. who)
	end
	local msg = "Линии — " .. table.concat(parts, " · ") .. "."
	if m.clashLoser == side then
		msg ..= " Вы уступили по линиям (+" .. Config.LostClashBonus .. " золота)."
	end
	if m.lostBuildings[1] + m.lostBuildings[2] > 0 then
		msg ..= " Потеряно построек: ваших " .. m.lostBuildings[side] .. ", вражеских " .. m.lostBuildings[enemy] .. "."
	end
	return msg
end

-- Матч начинает игрок starter. Если на сервере есть второй игрок, он играет за красную базу,
-- иначе за неё играет бот.
local function playMatch(m, starter)
	m.players = { starter, nil }
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= starter then
			m.players[2] = p
			break
		end
	end
	m.drafts = {}
	m.pending = {}
	m.phase = "prep"
	-- Раса игрока — та, что он выбрал на экране выбора; бот берёт случайную
	m.races = {}
	for side = 1, 2 do
		local p = m.players[side]
		local race = p and p:GetAttribute("Race")
		m.races[side] = Races.isValid(race) and race or (p and Races.Default or Races.random())
	end
	m.messages = {}
	for side = 1, 2 do
		m.messages[side] = "Враг играет за расу «" .. Races.get(m.races[3 - side]).name .. "». Соберите армию за столом с картой."
	end
	m.onSpawn = onSpawn
	m.onKill = onKill
	m.onShot = onShot
	m.onHit = onHit
	m.onLastStand = onLastStand
	m.onGateOpen = onGateOpen
	while not worldReady do
		if worldError then
			error("мир не построен: " .. worldError)
		end
		task.wait(0.2)
	end
	Visuals.setRaces(m.races[1], m.races[2]) -- замки перестраиваются, только если раса сменилась
	resetArena()
	Sim.buildBases(m)

	for turn = 1, Config.MaxTurns do
		if m.aborted then
			break
		end
		Sim.beginTurn(m, turn)

		-- Подготовка: ждём, пока все живые игроки подтвердят армию, или пока не выйдет время
		m.phase = "prep"
		m.drafts = {}
		m.pending = {}
		m.deadline = os.clock() + Config.PrepTime
		for side = 1, 2 do
			teleportToRoof(m, side)
		end
		sendState(m)
		while not allReady(m) and os.clock() < m.deadline and not m.aborted do
			leashToRoof(m)
			task.wait(0.2)
		end
		if m.aborted then
			break
		end

		local armies = {}
		for side = 1, 2 do
			local army, spent
			if m.players[side] then
				-- Кто не успел нажать «В бой!», отправляет то, что собрал к концу времени
				army, spent = Sim.validateDraft(m.drafts[side] or m.pending[side] or {}, m.gold[side], turn)
			else
				army, spent = Sim.botDraft(m, side)
			end
			armies[side] = army
			Sim.setCarry(m, side, spent)
		end

		-- Бой: игроки свободно ходят по карте и смотрят
		m.phase = "battle"
		setMessage(m, "Ход " .. turn .. ": бой! Можно спрыгнуть с крыши и смотреть вблизи.")
		sendState(m)
		runBattle(m, armies)
		if m.aborted or m.winner then
			break
		end
		m.messages = { turnSummary(m, 1), turnSummary(m, 2) }
	end

	if not m.aborted then
		Sim.decideWinner(m)
		m.phase = "ended"
		for side = 1, 2 do
			if m.winner == 0 then
				m.messages[side] = "Ничья."
			elseif m.winner == side then
				m.messages[side] = "Победа!"
			else
				m.messages[side] = "Поражение."
			end
		end
		sendState(m)
	end
end

-- Обёртка: что бы ни случилось внутри матча, арена освобождается, а игроки узнают об этом
local function runMatch(starter)
	local m = Sim.newMatch()
	currentMatch = m
	local ok, err = xpcall(playMatch, debug.traceback, m, starter)
	if not ok then
		warn("Матч прерван из-за ошибки: " .. tostring(err))
		m.aborted = true
		for side = 1, 2 do
			local player = m.players and m.players[side]
			if player then
				StateEvent:FireClient(player, { phase = "ended", message = "Матч прерван из-за ошибки на сервере. Начните новый." })
			end
		end
	end
	if m.aborted then
		clearArena() -- матч не доигран: убираем постройки и юнитов, чтобы не висели до следующего
	end
	if currentMatch == m then
		currentMatch = nil
	end
end

------------------------------------------------------------------
-- Подключения
------------------------------------------------------------------
local function sideOf(m, player)
	for side = 1, 2 do
		if m.players[side] == player then
			return side
		end
	end
	return nil
end

-- Расу можно сменить только между матчами: во время матча база и армия уже построены
ChooseRaceEvent.OnServerEvent:Connect(function(player, race)
	if not Races.isValid(race) then
		return
	end
	if currentMatch and (currentMatch.players[1] == player or currentMatch.players[2] == player) then
		return
	end
	player:SetAttribute("Race", race)
end)

NewMatchEvent.OnServerEvent:Connect(function(player)
	local m = currentMatch
	if m then
		if m.players and sideOf(m, player) then
			sendState(m) -- игрок уже в этом матче: просто напоминаем ему состояние
		else
			-- отдельная заметка, а не состояние матча: экран игрока не должен решить, что матч окончен
			StateEvent:FireClient(player, { notice = "Арена занята, подождите конца матча." })
		end
		return
	end
	task.spawn(runMatch, player)
end)

-- Черновик от клиента не доверенный: берём только таблицу разумного размера из простых полей.
-- Золото, ранги и лимиты позже проверяет Sim.validateDraft.
local function cleanDraft(draft)
	if type(draft) ~= "table" then
		return nil
	end
	local out = {}
	for i = 1, math.min(#draft, Config.ArmySlots) do
		local it = draft[i]
		if type(it) ~= "table" or type(it.class) ~= "string" or type(it.rank) ~= "number" or type(it.lane) ~= "number" then
			return nil
		end
		if not Config.Classes[it.class] or not Config.Ranks[it.rank] or not Config.LaneNames[it.lane] then
			return nil
		end
		out[i] = { class = it.class, rank = it.rank, lane = it.lane }
	end
	return out
end

local lastDraftAt = {} -- защита от слишком частых запросов

-- Клиент шлёт черновик при каждом изменении (ready = false) и по кнопке «В бой!» (ready = true).
DraftEvent.OnServerEvent:Connect(function(player, draft, ready, turn)
	local m = currentMatch
	if not m or m.phase ~= "prep" or os.clock() > (m.deadline or 0) then
		return
	end
	local side = sideOf(m, player)
	if not side or m.drafts[side] then
		return
	end
	if turn ~= nil and turn ~= m.turn then
		return -- опоздавший запрос с прошлого хода
	end
	local now = os.clock()
	if now - (lastDraftAt[player] or 0) < 0.08 then
		return
	end
	lastDraftAt[player] = now
	local clean = cleanDraft(draft)
	if not clean then
		return
	end
	m.pending[side] = clean
	if ready == true then
		m.drafts[side] = clean
		sendState(m) -- соперник видит, что вы готовы
	end
end)

-- Если игрок вышел, за его базу доигрывает бот. Если вышли оба, матч останавливается.
Players.PlayerRemoving:Connect(function(player)
	lastDraftAt[player] = nil
	local m = currentMatch
	if not m then
		return
	end
	local side = sideOf(m, player)
	if side then
		m.players[side] = nil
		if not m.players[1] and not m.players[2] then
			m.aborted = true
		end
	end
end)
