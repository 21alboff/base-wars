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
local Profiles = require(script.Parent:WaitForChild("Profiles")) -- сохранение прогресса: итоги матчей в статистику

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
local LobbyEvent = makeRemote("Lobby") -- клиент -> сервер: "bot" / "pvp" / "cancel" / "leave"; сервер -> клиент: состояние лобби
local ChooseRaceEvent = makeRemote("ChooseRace") -- клиент -> сервер: выбранная раса (id из Shared.Races)
-- сервер -> клиент: где стоят бойцы. Сервер больше не двигает модели сам (раньше это шло по сети 60 раз
-- в секунду на каждого бойца), а шлёт 10 раз в секунду короткую пачку чисел; клиент плавно ведёт модели сам.
-- Канал «ненадёжный»: потерянная пачка не догоняется, следующая всё равно придёт через 0,1 с.
local MoveEvent = Instance.new("UnreliableRemoteEvent")
MoveEvent.Name = "Move"
MoveEvent.Parent = remotes

------------------------------------------------------------------
-- Мир и арена
------------------------------------------------------------------
local Geo = Visuals.Geo
local SIDE_COLORS = Visuals.TeamColors
local SIM_DT = 0.1
-- Пачка движения: на бойца 10 байт (номер, x, y, z с точностью 1/16 стада, поворот). Ненадёжное событие
-- берёт не больше ~900 байт, поэтому бойцы режутся на пачки по MOVE_CHUNK. Стоящих бойцов шлём не каждый шаг,
-- а раз в MOVE_KEYFRAME шагов: так клиент, потерявший пачку, всё равно поставит их на место.
local MOVE_RECORD = 10
local MOVE_CHUNK = 70
local MOVE_KEYFRAME = 5
local nextUnitId = 0
local moveStep = 0
-- Правила пускают в ворота сразу после падения башен, поэтому решётка уходит быстро: проём виден почти сразу
local GATE_TWEEN = TweenInfo.new(1.0, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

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

-- Высота земли под точкой. Рельеф Roblox сглаживает воксели по сетке 4×4 стада, и на склонах у мостов он
-- выше расчётной высоты дороги: бойцы стояли по пояс в земле. Поэтому спрашиваем сам рельеф и настил дорог
-- и мостов (луч сверху вниз), а расчётная высота остаётся нижней границей. Ответы кешируются по клеткам в полстада:
-- рельеф во время боя не меняется.
local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
groundParams.IgnoreWater = true
local groundCache = {}
local groundReady = false

local function groundY(x, z)
	local base = Geo.walkHeight(x, z)
	if not groundReady then
		if not worldReady then
			return base -- мир ещё строится: рельеф и мосты не готовы, в кеш не пишем
		end
		local world = workspace:FindFirstChild("World")
		local roads = world and world:FindFirstChild("Roads")
		if not roads then
			return base -- мир ещё строится
		end
		groundParams.FilterDescendantsInstances = { workspace.Terrain, roads }
		groundReady = true
	end
	local key = math.floor(x * 2) * 100000 + math.floor(z * 2)
	local y = groundCache[key]
	if y == nil then
		local hit = workspace:Raycast(Vector3.new(x, base + 30, z), Vector3.new(0, -60, 0), groundParams)
		y = hit and math.max(base, math.min(hit.Position.Y, base + 8)) or base
		groundCache[key] = y
	end
	return y
end

local function partCFrame(e)
	-- покачивание на ходу, шаг и удары рисует клиент (BattleFX), сервер двигает только корень модели
	local y = groundY(e.x, e.z) + e.size[2] / 2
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
		nextUnitId = nextUnitId % 65000 + 1
		e.unitId = nextUnitId
		if e.model then
			e.model:SetAttribute("UnitId", e.unitId)
			-- модель двигает клиент: стриминг не должен выгружать её по месту, где она стоит на сервере
			pcall(function()
				e.model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
			end)
		end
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
		-- Ворота пали: клиенты больше не открывают и не закрывают их перед игроком
		gate.root.Parent:SetAttribute("Broken", true)
		TweenService:Create(gate.root, GATE_TWEEN, { CFrame = gate.open }):Play()
		fx({ k = "gate", pos = gate.closed.Position, time = GATE_TWEEN.Time })
	end
end

-- Где сущность сейчас. Бойцов двигает клиент, их деталь на сервере стоит там, где боец появился,
-- поэтому место бойца берётся из симуляции.
local function posOf(e)
	if e.kind == "building" then
		return e.part.Position
	end
	return partCFrame(e).Position
end

-- Выстрел: клиент рисует полёт по дуге. Стрелки пускают стрелу, осадные машины и башни бросают ядро.
local function onShot(a, b)
	if not (a.part and b.part) then
		return
	end
	local p1 = posOf(a) + Vector3.new(0, a.size[2] * 0.25, 0)
	local p2 = posOf(b)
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
		fx({ k = "hit", unit = a.model, target = b.kind ~= "building" and b.model or nil, pos = posOf(b), cls = a.class })
	end
end

local function onLastStand(citadel)
	if citadel.part then
		fx({ k = "stand", pos = citadel.part.Position - Vector3.new(0, citadel.size[2] / 2, 0), radius = Config.LastStandRadius })
	end
end

-- Следы повреждений на постройке: ниже 60% прочности из неё идёт дым, ниже 30% она горит.
-- Дым и огонь висят на невидимых деталях внутри модели и исчезают вместе с ней.
local function damageEmitter(e, dx, dy, dz)
	local p = Instance.new("Part")
	p.Name = "Damage"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Size = Vector3.new(2, 1, 2)
	p.CFrame = e.part.CFrame * CFrame.new(e.size[1] * dx, e.size[2] * dy, e.size[3] * dz)
	p.Parent = e.model
	return p
end

local function updateDamage(e)
	local frac = e.hp / e.maxHp
	local stage = (frac < 0.3 and 2) or (frac < 0.6 and 1) or 0
	if stage <= (e.damageStage or 0) or not (e.model and e.part) then
		return
	end
	e.damageStage = stage
	local big = e.btype == "Citadel"
	local spots = big and { { -0.25, 0.2, 0.2 }, { 0.28, 0.05, -0.25 }, { 0.05, 0.35, 0.3 } } or { { 0.15, 0.3, -0.1 } }
	for _, spot in ipairs(spots) do
		local holder = damageEmitter(e, spot[1] * (stage == 2 and -1 or 1), spot[2], spot[3])
		local smoke = Instance.new("Smoke")
		smoke.Color = (stage == 2) and Color3.fromRGB(60, 56, 54) or Color3.fromRGB(120, 116, 110)
		smoke.Opacity = (stage == 2) and 0.4 or 0.25
		smoke.RiseVelocity = 6
		smoke.Size = big and 6 or 3.5
		smoke.Parent = holder
		if stage == 2 then
			local fire = Instance.new("Fire")
			fire.Size = big and 9 or 6
			fire.Heat = 12
			fire.Parent = holder
			local light = Instance.new("PointLight")
			light.Color = Color3.fromRGB(255, 150, 70)
			light.Range = big and 26 or 16
			light.Brightness = 1.2
			light.Parent = holder
		end
	end
	-- со стены сыплются камни
	fx({ k = "crumble", pos = e.part.Position, size = Vector3.new(e.size[1], e.size[2], e.size[3]) })
end

local function q16(v)
	return math.clamp(math.floor(v * 16 + 0.5), -32768, 32767)
end

local function sendMoves(m)
	moveStep += 1
	local keyframe = moveStep % MOVE_KEYFRAME == 0
	local list = {}
	for _, u in ipairs(m.units) do
		if u.hp > 0 and u.part and u.unitId then
			local y = groundY(u.x, u.z) + u.size[2] / 2
			local yaw = math.atan2(-u.fx, -u.fz) -- перед модели смотрит в -Z
			local key = q16(u.x) .. ":" .. q16(y) .. ":" .. q16(u.z) .. ":" .. math.floor(yaw * 1000)
			if keyframe or key ~= u.sentKey then
				u.sentKey = key
				table.insert(list, { u.unitId, u.x, y, u.z, yaw })
			end
		end
	end
	local i = 1
	while i <= #list do
		local n = math.min(MOVE_CHUNK, #list - i + 1)
		local b = buffer.create(n * MOVE_RECORD)
		for j = 0, n - 1 do
			local r = list[i + j]
			local o = j * MOVE_RECORD
			buffer.writeu16(b, o, r[1])
			buffer.writei16(b, o + 2, q16(r[2]))
			buffer.writei16(b, o + 4, q16(r[3]))
			buffer.writei16(b, o + 6, q16(r[4]))
			buffer.writei16(b, o + 8, math.clamp(math.floor(r[5] / math.pi * 32767 + 0.5), -32767, 32767))
		end
		MoveEvent:FireAllClients(b)
		i += n
	end
end

local function syncVisuals(m)
	sendMoves(m)
	for _, list in ipairs({ m.units, m.buildings }) do
		for _, e in ipairs(list) do
			if e.hp > 0 and e.bar then
				e.bar.Size = UDim2.fromScale(math.clamp(e.hp / e.maxHp, 0, 1), 1)
				if e.kind == "building" then
					updateDamage(e)
				end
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
				matchId = m.id,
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

local function runBattle(m, armies, lastTurn)
	fxQueue = {}
	table.clear(groundCache) -- мир могли перестроить между боями: высоты земли меряются заново
	Sim.startBattle(m, armies)
	local elapsed = 0
	local cheered = {}
	while elapsed < Config.BattleTime and not m.aborted do
		local done = Sim.step(m, SIM_DT)
		syncVisuals(m)
		-- линия очищена: её победители коротко радуются (клиент), бой идёт дальше
		for lane = 1, 3 do
			local w = m.laneWinner[lane]
			if w and not cheered[lane] then
				cheered[lane] = true
				fx({ k = "cheer", side = w, lane = lane })
			end
		end
		flushFx()
		if done then
			break
		end
		task.wait(SIM_DT)
		elapsed += SIM_DT
	end
	-- последний ход без павшей Цитадели: победитель по прочности построек решается сейчас, пока бойцы на поле,
	-- иначе праздновать было бы некому (прочность от Sim.endBattle не меняется)
	if lastTurn and not m.winner and not m.aborted then
		Sim.decideWinner(m)
	end
	-- матч решён: выжившие победители празднуют, проигравшие сникают, и только потом поле пустеет
	if m.winner and m.winner ~= 0 and not m.aborted then
		fx({ k = "cheer", side = m.winner })
		flushFx()
		task.wait(Config.VictoryPause or 3.5)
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
-- Матч между first и second. Если second нет, за красную базу играет бот.
local function playMatch(m, first, second)
	-- m.players уже задал runMatch: если кто-то успел выйти, его место занято ботом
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
	-- Кто остался гулять у замков после прошлого матча, уходит на площадку лобби:
	-- при смене расы замок перестраивается, и пол под ним на миг исчезает.
	local lobbySpawn = workspace:FindFirstChild("LobbySpawn")
	for _, p in ipairs(Players:GetPlayers()) do
		local character = p.Character
		local rootPart = character and character.PrimaryPart
		if lobbySpawn and rootPart and m.players[1] ~= p and m.players[2] ~= p
			and math.abs(math.abs(rootPart.Position.X) - Config.Map.CitadelX) < Config.Map.CastleRadius + 20 then
			character:PivotTo(lobbySpawn.CFrame + Vector3.new(0, 4, 0))
		end
	end
	Visuals.setRaces(m.races[1], m.races[2]) -- замки перестраиваются, только если раса сменилась
	resetArena()
	Sim.buildBases(m)

	for turn = 1, Config.MaxTurns do
		if m.aborted then
			break
		end
		Sim.beginTurn(m, turn)
		workspace:SetAttribute("BattleTurn", turn)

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
		runBattle(m, armies, turn == Config.MaxTurns)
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
		-- В профиль: итог матча для статистики и наград дня и недели
		for side = 1, 2 do
			local p = m.players[side]
			if p then
				local result = (m.winner == 0 and "draw") or (m.winner == side and "win") or "lose"
				Profiles.recordMatch(p, result, m.profileMode)
			end
		end
	end
end

------------------------------------------------------------------
-- Лобби: очередь на арену
------------------------------------------------------------------
-- Арена на сервере одна. Игрок выбирает «бой с ботом» или «бой с игроком» и встаёт в очередь.
-- Когда арена свободна, сервер берёт из очереди первую пару на бой с игроком или первого желающего на бой с ботом.
local queue = {} -- { player = Player, mode = "bot" | "pvp" }
local startNext -- объявлено ниже

local function sideOf(m, player)
	for side = 1, 2 do
		if m.players and m.players[side] == player then
			return side
		end
	end
	return nil
end

local function queueIndex(player)
	for i, q in ipairs(queue) do
		if q.player == player then
			return i
		end
	end
	return nil
end

local function removeFromQueue(player)
	local i = queueIndex(player)
	if i then
		table.remove(queue, i)
	end
end

-- Что сейчас происходит на арене, одной строкой для лобби
local function arenaLine()
	local m = currentMatch
	if not m or not m.players then
		return nil
	end
	local names = {}
	for side = 1, 2 do
		local p = m.players[side]
		names[side] = p and p.DisplayName or "бот"
	end
	return string.format("%s против %s, ход %d из %d", names[1], names[2], m.turn or 1, Config.MaxTurns)
end

-- Каждому игроку уходит его статус: в матче, в очереди или свободен
local function sendLobby(only)
	local waitingPvp = 0
	for _, q in ipairs(queue) do
		if q.mode == "pvp" then
			waitingPvp += 1
		end
	end
	local arena = arenaLine()
	for _, p in ipairs(only and { only } or Players:GetPlayers()) do
		local status, mode, position = "idle", nil, nil
		if currentMatch and sideOf(currentMatch, p) then
			status = "playing"
		else
			local i = queueIndex(p)
			if i then
				status, mode, position = "queued", queue[i].mode, i
			end
		end
		LobbyEvent:FireClient(p, {
			status = status,
			mode = mode,
			position = position,
			queueSize = #queue,
			waitingPvp = waitingPvp,
			arena = arena,
			online = #Players:GetPlayers(),
		})
	end
end

-- Обёртка: что бы ни случилось внутри матча, арена освобождается, а игроки узнают об этом
local matchCounter = 0
local function runMatch(first, second)
	local m = Sim.newMatch()
	matchCounter += 1
	m.id = matchCounter -- клиент возвращает его с каждым действием: действие из прошлого матча не заденет новый
	currentMatch = m
	m.players = { first, second }
	m.profileMode = second and "pvp" or "bot"
	-- Герои (Server.Heroes) по этим меткам знают, чей алтарь и сколько ждать возрождения
	for side, p in ipairs({ first, second }) do
		p:SetAttribute("MatchSide", side)
	end
	sendLobby()
	local ok, err = xpcall(playMatch, debug.traceback, m, first, second)
	workspace:SetAttribute("BattleTurn", nil)
	for _, p in ipairs({ first, second }) do
		if p.Parent then
			p:SetAttribute("MatchSide", nil)
		end
	end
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
	sendLobby()
	task.defer(startNext) -- арена свободна: запускаем следующих из очереди
end

function startNext()
	if currentMatch then
		return
	end
	-- вышедших из игры в очереди быть не должно, но проверяем
	for i = #queue, 1, -1 do
		if queue[i].player.Parent ~= Players then
			table.remove(queue, i)
		end
	end
	-- Арену получает тот, кто раньше встал в очередь: заявка на бота или пара на бой с игроком
	-- (пара считается по месту её первого участника).
	local firstPvp, secondPvp, firstBot = nil, nil, nil
	for i, q in ipairs(queue) do
		if q.mode == "pvp" then
			if not firstPvp then
				firstPvp = i
			elseif not secondPvp then
				secondPvp = i
			end
		elseif q.mode == "bot" and not firstBot then
			firstBot = i
		end
	end
	if secondPvp and (not firstBot or firstPvp < firstBot) then
		local a, b = queue[firstPvp].player, queue[secondPvp].player
		table.remove(queue, secondPvp)
		table.remove(queue, firstPvp)
		task.spawn(runMatch, a, b)
		return
	end
	if firstBot then
		local p = queue[firstBot].player
		table.remove(queue, firstBot)
		task.spawn(runMatch, p, nil)
		return
	end
	sendLobby()
end

-- Игрок покидает матч (вышел из игры или нажал «Выйти из матча»): за его базу доигрывает бот.
-- Если людей в матче не осталось, матч останавливается и арена освобождается.
local function dropFromMatch(m, side, stillOnline)
	local player = m.players[side]
	m.players[side] = nil
	if player and m.phase ~= "ended" then
		Profiles.recordMatch(player, "left", m.profileMode) -- вышел до конца: матч в счётчики наград не идёт
	end
	if player and player.Parent then
		player:SetAttribute("MatchSide", nil)
	end
	local other = m.players[3 - side]
	if not other then
		m.aborted = true
	elseif m.messages then
		m.messages[3 - side] = "Соперник вышел из матча. За его базу доигрывает бот."
		sendState(m)
	end
	if stillOnline and player then
		StateEvent:FireClient(player, { phase = "ended", message = "Вы вышли из матча." })
		local character = player.Character
		local spawn = workspace:FindFirstChild("LobbySpawn")
		if character and character.PrimaryPart and spawn then
			character:PivotTo(spawn.CFrame + Vector3.new(0, 4, 0))
		end
	end
	sendLobby()
end

------------------------------------------------------------------
-- Подключения
------------------------------------------------------------------
local function enqueue(player, mode)
	if currentMatch and sideOf(currentMatch, player) then
		sendState(currentMatch) -- игрок уже в матче: просто напоминаем ему состояние
		return
	end
	local at = queueIndex(player)
	if at and queue[at].mode == mode then
		sendLobby(player) -- повтор той же заявки место в очереди не меняет
		return
	end
	removeFromQueue(player)
	table.insert(queue, { player = player, mode = mode })
	if currentMatch then
		sendLobby()
	else
		startNext()
	end
end

local lastLobbyAt = {}

local function lobbyTooOften(player)
	local now = os.clock()
	if now - (lastLobbyAt[player] or 0) < 0.3 then
		return true
	end
	lastLobbyAt[player] = now
	return false
end

LobbyEvent.OnServerEvent:Connect(function(player, action, matchId)
	if lobbyTooOften(player) then
		return
	end
	if action == "bot" or action == "pvp" then
		enqueue(player, action)
	elseif action == "cancel" then
		removeFromQueue(player)
		sendLobby()
	elseif action == "leave" then
		local m = currentMatch
		local side = m and sideOf(m, player)
		if side and matchId == m.id then -- выход из прошлого матча не должен задеть новый
			dropFromMatch(m, side, true)
		end
	elseif action == "hello" then
		sendLobby(player)
	end
end)

-- Расу можно сменить только между матчами: во время матча база и армия уже построены
local lastRaceAt = {}
ChooseRaceEvent.OnServerEvent:Connect(function(player, race)
	if not Races.isValid(race) then
		return
	end
	local now = os.clock()
	if player:GetAttribute("Race") ~= race and now - (lastRaceAt[player] or 0) < 0.1 then
		return
	end
	lastRaceAt[player] = now
	if currentMatch and (currentMatch.players[1] == player or currentMatch.players[2] == player) then
		return
	end
	player:SetAttribute("Race", race)
end)

-- Старая кнопка «Новый матч»: то же, что «бой с ботом»
NewMatchEvent.OnServerEvent:Connect(function(player)
	if lobbyTooOften(player) then
		return
	end
	enqueue(player, "bot")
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
DraftEvent.OnServerEvent:Connect(function(player, draft, ready, turn, matchId)
	local m = currentMatch
	if not m or m.phase ~= "prep" or os.clock() > (m.deadline or 0) then
		return
	end
	local side = sideOf(m, player)
	if not side or m.drafts[side] then
		return
	end
	if turn ~= m.turn or matchId ~= m.id then
		return -- опоздавший запрос с прошлого хода или матча, либо запрос без номера хода
	end
	-- Частоту ограничиваем только у автосохранений. Подтверждение «В бой!» одно на ход
	-- (после него m.drafts[side] закрывает приём), и терять его нельзя: иначе клиент считает
	-- армию отправленной, а сервер ждёт таймера и берёт прошлый черновик.
	if ready ~= true then
		local now = os.clock()
		if now - (lastDraftAt[player] or 0) < 0.08 then
			return
		end
		lastDraftAt[player] = now
	end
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

-- Игрок вышел из игры: убираем его из очереди, а в матче за его базу доигрывает бот
Players.PlayerRemoving:Connect(function(player)
	lastDraftAt[player] = nil
	lastLobbyAt[player] = nil
	lastRaceAt[player] = nil
	removeFromQueue(player)
	local m = currentMatch
	local side = m and sideOf(m, player)
	if side then
		dropFromMatch(m, side, false)
	else
		sendLobby()
	end
end)

Players.PlayerAdded:Connect(function()
	task.delay(2, sendLobby)
end)
