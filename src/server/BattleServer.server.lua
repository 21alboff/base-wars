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
task.spawn(function()
	Visuals.buildWorld()
	worldReady = true
end)

local function resetArena()
	if arena then
		arena:Destroy()
	end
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
	local y = Geo.walkHeight(e.x, e.z) + e.size[2] / 2
	if e.moving then
		y += math.abs(math.sin(os.clock() * 9 + e.phase)) * 0.22 -- лёгкое покачивание на ходу
	end
	local pos = Vector3.new(e.x, y, e.z)
	return CFrame.lookAt(pos, pos + Vector3.new(e.fx, 0, e.fz))
end

local function onSpawn(e)
	local labelText
	if e.kind == "building" then
		e.part, e.model = Visuals.buildBuilding(e, arena)
		labelText = e.name
	else
		e.phase = math.random() * 6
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
	if e.model then
		e.model:Destroy()
		e.model = nil
		e.part = nil
	end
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
	end
end

-- Выстрел: стрела летит от стрелка к цели, осадные и башни бросают ядро
local function onShot(a, b)
	if not (a.part and b.part) then
		return
	end
	local p1 = a.part.Position + Vector3.new(0, a.size[2] * 0.25, 0)
	local p2 = b.part.Position
	local dist = (p2 - p1).Magnitude
	if dist < 0.5 then
		return
	end
	local shot = Instance.new("Part")
	shot.Anchored = true
	shot.CanCollide = false
	shot.CanQuery = false
	shot.CanTouch = false
	shot.CastShadow = false
	local heavy = a.kind == "building" or a.class == "Siege"
	if heavy then
		shot.Shape = Enum.PartType.Ball
		shot.Size = Vector3.new(1.3, 1.3, 1.3)
		shot.Material = Enum.Material.Slate
		shot.Color = Color3.fromRGB(70, 70, 74)
	else
		shot.Size = Vector3.new(0.14, 0.14, 2.6)
		shot.Material = Enum.Material.Wood
		shot.Color = Color3.fromRGB(150, 120, 80)
	end
	shot.CFrame = CFrame.lookAt(p1, p2)
	shot.Parent = arena
	local flight = math.clamp(dist / 110, 0.12, 0.45)
	TweenService:Create(shot, TweenInfo.new(flight, Enum.EasingStyle.Linear), { CFrame = CFrame.lookAt(p2, p2 + (p2 - p1)) }):Play()
	Debris:AddItem(shot, flight + 0.03)
end

local function onLastStand(citadel)
	if not citadel.part then
		return
	end
	local fx = Instance.new("Part")
	fx.Shape = Enum.PartType.Ball
	fx.Anchored = true
	fx.CanCollide = false
	fx.CanQuery = false
	fx.Material = Enum.Material.Neon
	fx.Color = Color3.fromRGB(255, 220, 90)
	fx.Transparency = 0.6
	fx.Size = Vector3.new(1, 1, 1) * Config.LastStandRadius * 2
	fx.Position = citadel.part.Position - Vector3.new(0, citadel.size[2] / 2, 0)
	fx.Parent = arena
	Debris:AddItem(fx, 0.4)
end

local function syncVisuals(m)
	for _, u in ipairs(m.units) do
		if u.hp > 0 and u.part then
			u.moving = math.abs(u.x - u.lastX) + math.abs(u.z - u.lastZ) > 0.01
			u.lastX, u.lastZ = u.x, u.z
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
	Sim.startBattle(m, armies)
	local elapsed = 0
	while elapsed < Config.BattleTime and not m.aborted do
		local done = Sim.step(m, SIM_DT)
		syncVisuals(m)
		if done then
			break
		end
		task.wait(SIM_DT)
		elapsed += SIM_DT
	end
	Sim.endBattle(m)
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
local function runMatch(starter)
	local m = Sim.newMatch()
	m.players = { starter, nil }
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= starter then
			m.players[2] = p
			break
		end
	end
	m.drafts = {}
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
	m.onLastStand = onLastStand
	m.onGateOpen = onGateOpen
	currentMatch = m
	while not worldReady do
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
				army, spent = Sim.validateDraft(m.drafts[side] or {}, m.gold[side], turn)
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
	currentMatch = nil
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
	if currentMatch then
		StateEvent:FireClient(player, { phase = "ended", message = "Арена занята, подождите конца матча." })
		return
	end
	task.spawn(runMatch, player)
end)

DraftEvent.OnServerEvent:Connect(function(player, draft)
	local m = currentMatch
	if not m or m.phase ~= "prep" then
		return
	end
	local side = sideOf(m, player)
	if side and not m.drafts[side] then
		m.drafts[side] = draft
		sendState(m) -- соперник видит, что вы готовы
	end
end)

-- Если игрок вышел, за его базу доигрывает бот. Если вышли оба, матч останавливается.
Players.PlayerRemoving:Connect(function(player)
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
