-- Script "BattleServer" -> ServerScriptService
-- Прототип боя «база на базу»: игрок против бота, до 7 ходов, карта с тремя линиями.
-- Вся логика боя лежит в Shared.BattleSim, здесь только графика, ходы и связь с клиентом.
-- Рассчитан на одного игрока в Studio (Play). Арена одна на сервер.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Sim = require(Shared:WaitForChild("BattleSim")).new(Config)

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

------------------------------------------------------------------
-- Арена
------------------------------------------------------------------
local GROUND_Y = 1 -- верх площадки
local SIDE_COLORS = { Color3.fromRGB(60, 120, 230), Color3.fromRGB(220, 70, 60) }
local SIM_DT = 0.1
local Map = Config.Map

local arena = nil
local currentMatch = nil

local function rgb(c)
	return Color3.fromRGB(c[1], c[2], c[3])
end

local function flatPart(name, size, cframe, color, material)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.Parent = arena
	return p
end

local function resetArena()
	if arena then
		arena:Destroy()
	end
	arena = Instance.new("Folder")
	arena.Name = "Arena"
	arena.Parent = workspace

	local gs = Map.GroundSize
	local ground = flatPart("Ground", Vector3.new(gs[1], 1, gs[2]), CFrame.new(0, GROUND_Y - 0.5, 0),
		Color3.fromRGB(110, 170, 80), Enum.Material.Grass)
	ground.CanCollide = true

	-- Река посередине карты
	flatPart("River", Vector3.new(7, 0.06, gs[2]), CFrame.new(0, GROUND_Y + 0.03, 0),
		Color3.fromRGB(70, 150, 220), Enum.Material.SmoothPlastic)

	-- Дороги трёх линий: отрезки по точкам изгиба
	local xs = { -Map.CitadelX, -Map.LaneEndX, -Map.FlatHalf, Map.FlatHalf, Map.LaneEndX, Map.CitadelX }
	for lane = 1, 3 do
		for i = 1, #xs - 1 do
			local a = Vector3.new(xs[i], GROUND_Y + 0.06, Sim.laneZ(lane, xs[i]))
			local b = Vector3.new(xs[i + 1], GROUND_Y + 0.06, Sim.laneZ(lane, xs[i + 1]))
			local len = (b - a).Magnitude
			flatPart("Road" .. lane, Vector3.new(9, 0.08, len + 4), CFrame.lookAt((a + b) / 2, b),
				Color3.fromRGB(205, 180, 130), Enum.Material.Sand)
		end

		local sign = flatPart("LaneSign" .. lane, Vector3.new(1, 1, 1),
			CFrame.new(0, GROUND_Y + 4, Map.LaneOffset[lane]), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic)
		sign.Transparency = 1
		local gui = Instance.new("BillboardGui")
		gui.Size = UDim2.fromOffset(90, 26)
		gui.AlwaysOnTop = true
		gui.Parent = sign
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.Text = Config.LaneNames[lane]
		label.TextColor3 = Color3.fromRGB(255, 245, 200)
		label.TextStrokeTransparency = 0.2
		label.Font = Enum.Font.GothamBold
		label.TextScaled = true
		label.Parent = gui
	end
end

------------------------------------------------------------------
-- Графика сущностей (пока простые блоки)
------------------------------------------------------------------
local function makeHealthBar(part, height, labelText)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(70, 22)
	gui.StudsOffset = Vector3.new(0, height, 0)
	gui.AlwaysOnTop = true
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
	local y = GROUND_Y + e.size[2] / 2
	local pos = Vector3.new(e.x, y, e.z)
	if e.kind == "unit" then
		return CFrame.lookAt(pos, pos + Vector3.new(e.fx, 0, e.fz))
	end
	return CFrame.new(pos)
end

local function onSpawn(e)
	local color, material, labelText
	if e.kind == "building" then
		color = SIDE_COLORS[e.side]:Lerp(Color3.fromRGB(150, 150, 150), 0.45)
		material = Enum.Material.Slate
		labelText = e.name
	else
		local cls = Config.Classes[e.class]
		color = rgb(cls.color):Lerp(SIDE_COLORS[e.side], 0.35)
		material = Enum.Material.SmoothPlastic
		labelText = cls.short .. " " .. Config.Ranks[e.rank].roman
		if e.isMilitia then
			labelText = "Ополч."
			color = color:Lerp(Color3.fromRGB(120, 120, 120), 0.5)
		end
	end
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.Size = Vector3.new(e.size[1], e.size[2], e.size[3])
	part.Color = color
	part.Material = material
	part.CFrame = partCFrame(e)
	part.Parent = arena
	e.part = part
	e.bar = makeHealthBar(part, e.size[2] / 2 + 1.5, labelText)
end

local function onKill(e)
	if e.part then
		e.part:Destroy()
		e.part = nil
	end
end

local function onShot(a, b)
	if not (a.part and b.part) then
		return
	end
	local p1 = a.part.Position
	local p2 = b.part.Position
	local len = (p2 - p1).Magnitude
	if len < 0.1 then
		return
	end
	local beam = Instance.new("Part")
	beam.Anchored = true
	beam.CanCollide = false
	beam.CanQuery = false
	beam.Material = Enum.Material.Neon
	beam.Color = SIDE_COLORS[a.side]
	beam.Size = Vector3.new(0.2, 0.2, len)
	beam.CFrame = CFrame.lookAt(p1, p2) * CFrame.new(0, 0, -len / 2)
	beam.Parent = arena
	Debris:AddItem(beam, 0.12)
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
	fx.Position = citadel.part.Position
	fx.Parent = arena
	Debris:AddItem(fx, 0.4)
end

local function syncVisuals(m)
	for _, u in ipairs(m.units) do
		if u.hp > 0 and u.part then
			u.part.CFrame = partCFrame(u)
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
		local b = m.towers[side][lane]
		t[lane] = math.max(b.hp, 0) / b.maxHp
	end
	return t
end

local function sendState(m)
	local myHp, myMax = Sim.buildingHp(m, 1)
	local enHp, enMax = Sim.buildingHp(m, 2)
	local timeLeft = 0
	if m.phase == "prep" and m.deadline then
		timeLeft = math.max(0, m.deadline - os.clock())
	end
	StateEvent:FireClient(m.player, {
		phase = m.phase,
		turn = m.turn,
		maxTurns = Config.MaxTurns,
		gold = m.gold[1],
		timeLeft = timeLeft,
		enemyLastArmy = m.lastArmy[2],
		message = m.message,
		myHp = myHp,
		myMaxHp = myMax,
		enemyHp = enHp,
		enemyMaxHp = enMax,
		myTowers = towerState(m, 1),
		enemyTowers = towerState(m, 2),
		winner = m.winner,
	})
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

local function laneSummary(m)
	local parts = {}
	for lane = 1, 3 do
		local w = m.laneWinner[lane]
		local who = "ничья"
		if w == 1 then
			who = "вы"
		elseif w == 2 then
			who = "враг"
		end
		table.insert(parts, Config.LaneNames[lane] .. ": " .. who)
	end
	return table.concat(parts, " · ")
end

local function runMatch(player)
	local m = Sim.newMatch()
	m.player = player
	m.phase = "prep"
	m.message = "Распределите войска по трём линиям."
	m.onSpawn = onSpawn
	m.onKill = onKill
	m.onShot = onShot
	m.onLastStand = onLastStand
	currentMatch = m
	resetArena()
	Sim.buildBases(m)

	for turn = 1, Config.MaxTurns do
		if m.aborted then
			break
		end
		Sim.beginTurn(m, turn)

		-- Подготовка
		m.phase = "prep"
		m.playerDraft = nil
		m.deadline = os.clock() + Config.PrepTime
		sendState(m)
		while not m.playerDraft and os.clock() < m.deadline and not m.aborted do
			task.wait(0.2)
		end
		if m.aborted then
			break
		end

		local pArmy, pSpent = Sim.validateDraft(m.playerDraft or {}, m.gold[1], turn)
		local bArmy, bSpent = Sim.botDraft(m, 2)
		Sim.setCarry(m, 1, pSpent)
		Sim.setCarry(m, 2, bSpent)

		-- Бой
		m.phase = "battle"
		m.message = "Ход " .. turn .. ": бой!"
		sendState(m)
		runBattle(m, { pArmy, bArmy })
		if m.aborted or m.winner then
			break
		end

		local msg = "Линии — " .. laneSummary(m) .. "."
		if m.clashLoser == 1 then
			msg ..= " Вы уступили по линиям (+" .. Config.LostClashBonus .. " золота)."
		end
		if m.lostBuildings[1] + m.lostBuildings[2] > 0 then
			msg ..= " Потеряно построек: ваших " .. m.lostBuildings[1] .. ", вражеских " .. m.lostBuildings[2] .. "."
		end
		m.message = msg
	end

	if not m.aborted then
		Sim.decideWinner(m)
		m.phase = "ended"
		if m.winner == 1 then
			m.message = "Победа!"
		elseif m.winner == 2 then
			m.message = "Поражение."
		else
			m.message = "Ничья."
		end
		sendState(m)
	end
	currentMatch = nil
end

------------------------------------------------------------------
-- Подключения
------------------------------------------------------------------
NewMatchEvent.OnServerEvent:Connect(function(player)
	if currentMatch then
		StateEvent:FireClient(player, { phase = "ended", message = "Арена занята, подождите конца матча." })
		return
	end
	task.spawn(runMatch, player)
end)

DraftEvent.OnServerEvent:Connect(function(player, draft)
	local m = currentMatch
	if m and m.player == player and m.phase == "prep" and not m.playerDraft then
		m.playerDraft = draft
	end
end)

Players.PlayerRemoving:Connect(function(player)
	if currentMatch and currentMatch.player == player then
		currentMatch.aborted = true
	end
end)
