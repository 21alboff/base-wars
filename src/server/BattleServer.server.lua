-- Script "BattleServer" -> ServerScriptService
-- Прототип боя «база на базу»: игрок против бота, до 7 ходов.
-- Рассчитан на одного игрока в Studio (Play). Арена одна на сервер.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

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
-- Константы арены
------------------------------------------------------------------
local GROUND_Y = 1 -- верх площадки
local SIDE_COLORS = { Color3.fromRGB(60, 120, 230), Color3.fromRGB(220, 70, 60) }
local ROW_X = { 14, 19, 24 } -- расстояние рядов от центра (передний, средний, задний)
local SIM_DT = 0.1

local arena = nil
local currentMatch = nil

local function sideSign(side)
	return side == 1 and -1 or 1
end

local function resetArena()
	if arena then
		arena:Destroy()
	end
	arena = Instance.new("Folder")
	arena.Name = "Arena"
	arena.Parent = workspace

	local ground = Instance.new("Part")
	ground.Name = "Ground"
	ground.Anchored = true
	ground.Size = Vector3.new(190, 1, 60)
	ground.Position = Vector3.new(0, GROUND_Y - 0.5, 0)
	ground.Color = Color3.fromRGB(110, 170, 80)
	ground.Material = Enum.Material.Grass
	ground.TopSurface = Enum.SurfaceType.Smooth
	ground.Parent = arena

	local mid = Instance.new("Part")
	mid.Name = "MidLine"
	mid.Anchored = true
	mid.CanCollide = false
	mid.Size = Vector3.new(0.5, 0.05, 60)
	mid.Position = Vector3.new(0, GROUND_Y + 0.03, 0)
	mid.Color = Color3.fromRGB(240, 240, 220)
	mid.Material = Enum.Material.SmoothPlastic
	mid.Parent = arena
end

------------------------------------------------------------------
-- Сущности (юниты и постройки)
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

local function newEntity(data, size, color, x, z, labelText, material)
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.Size = size
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.Position = Vector3.new(x, GROUND_Y + size.Y / 2, z)
	part.Parent = arena

	data.part = part
	data.pos = Vector3.new(x, 0, z)
	data.halfHeight = size.Y / 2
	data.radius = math.max(size.X, size.Z) / 2
	data.maxHp = data.hp
	data.cd = 0
	data.bar = makeHealthBar(part, size.Y / 2 + 1.5, labelText)
	return data
end

local function buildBase(m, side)
	local sgn = sideSign(side)
	local color = SIDE_COLORS[side]:Lerp(Color3.fromRGB(150, 150, 150), 0.45)

	local function add(btype, size, x, z)
		local cfg = Config.Buildings[btype]
		local b = newEntity({
			kind = "building",
			btype = btype,
			side = side,
			hp = cfg.hp,
			dmg = cfg.dmg or 0,
			range = cfg.range or 0,
			cooldown = cfg.cooldown or 1,
			layer = cfg.layer,
		}, size, color, x, z, cfg.name, Enum.Material.Slate)
		table.insert(m.buildings, b)
		return b
	end

	add("Tower", Vector3.new(5, 12, 5), sgn * 52, -12)
	add("Tower", Vector3.new(5, 12, 5), sgn * 52, 12)
	add("Wall", Vector3.new(3, 7, 26), sgn * 62, 0)
	add("Barracks", Vector3.new(8, 7, 8), sgn * 70, 18)
	add("Citadel", Vector3.new(11, 16, 11), sgn * 78, 0)
end

local function spawnUnit(m, side, class, rank, x, z, isMilitia)
	local cls = Config.Classes[class]
	local rk = Config.Ranks[rank]
	local scale = 1 + 0.25 * (rank - 1)
	local color = cls.color:Lerp(SIDE_COLORS[side], 0.35)
	local label = cls.short .. " " .. rk.roman
	if isMilitia then
		label = "Ополч."
		color = color:Lerp(Color3.fromRGB(120, 120, 120), 0.5)
	end
	local u = newEntity({
		kind = "unit",
		side = side,
		class = class,
		rank = rank,
		hp = cls.hp * rk.mult,
		dmg = cls.dmg * rk.mult,
		range = cls.range,
		speed = cls.speed,
		cooldown = cls.cooldown,
		strongVs = cls.strongVs,
		buildingMult = cls.buildingMult,
		hold = isMilitia,
		isMilitia = isMilitia,
	}, cls.size * scale, color, x, z, label)
	table.insert(m.units, u)
	return u
end

local function spawnArmy(m, side, army)
	local sgn = sideSign(side)
	local rows = { {}, {}, {} }
	for _, it in ipairs(army) do
		table.insert(rows[it.row], it)
	end
	for r = 1, 3 do
		local n = #rows[r]
		for i, it in ipairs(rows[r]) do
			local z = (i - (n + 1) / 2) * 4
			spawnUnit(m, side, it.class, it.rank, sgn * ROW_X[r], z, false)
		end
	end
end

local function spawnMilitia(m, side)
	for _, b in ipairs(m.buildings) do
		if b.side == side and b.btype == "Barracks" and b.hp > 0 then
			local sgn = sideSign(side)
			local count = Config.Buildings.Barracks.militia
			for i = 1, count do
				local z = (i - (count + 1) / 2) * 6
				spawnUnit(m, side, "Spear", 1, sgn * 57, z, true)
			end
		end
	end
end

------------------------------------------------------------------
-- Боевая логика
------------------------------------------------------------------
local function flatDist(a, b)
	return Vector3.new(b.pos.X - a.pos.X, 0, b.pos.Z - a.pos.Z).Magnitude
end

local function effectiveDist(a, b)
	return flatDist(a, b) - a.radius - b.radius
end

local function shotFx(a, b)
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

local function kill(m, e)
	e.hp = 0
	if e.part then
		e.part:Destroy()
		e.part = nil
	end
	if e.kind == "building" then
		m.lostBuildings[e.side] += 1
		if e.btype == "Citadel" then
			m.winner = 3 - e.side
		end
	end
end

local function isShielded(m, b)
	if b.btype ~= "Citadel" then
		return false
	end
	for _, other in ipairs(m.buildings) do
		if other.side == b.side and other.btype == "Tower" and other.hp > 0 then
			return true
		end
	end
	return false
end

local function lastStand(m, citadel)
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

	for _, u in ipairs(m.units) do
		if u.side ~= citadel.side and u.hp > 0 and effectiveDist(citadel, u) <= Config.LastStandRadius then
			u.hp -= Config.LastStandDamage
			if u.hp <= 0 then
				kill(m, u)
			end
		end
	end
end

local function applyDamage(m, attacker, target)
	if target.hp <= 0 then
		return
	end
	local d = attacker.dmg
	if target.kind == "building" then
		if isShielded(m, target) then
			return
		end
		d *= (attacker.buildingMult or 1)
	else
		if attacker.strongVs and target.class == attacker.strongVs then
			d *= Config.CounterMult
		end
		if target.class == "Siege" and attacker.kind == "unit" then
			d *= Config.SiegeVulnerability
		end
	end

	target.hp -= d
	if target.hp <= 0 then
		kill(m, target)
		return
	end

	if target.btype == "Citadel"
		and not m.lastStandUsed[target.side]
		and target.hp < target.maxHp * Config.LastStandThreshold
	then
		m.lastStandUsed[target.side] = true
		lastStand(m, target)
	end
end

-- Сначала враги-юниты, потом постройки по слоям: башни -> стена/казарма -> Цитадель.
local function pickTarget(m, u)
	local enemySide = 3 - u.side
	local best, bestD = nil, math.huge

	for _, e in ipairs(m.units) do
		if e.side == enemySide and e.hp > 0 then
			local d = flatDist(u, e)
			if d < bestD then
				best, bestD = e, d
			end
		end
	end
	if best then
		if u.hold and bestD > Config.MilitiaAggro then
			return nil
		end
		return best
	end
	if u.hold then
		return nil
	end

	local minLayer = math.huge
	for _, b in ipairs(m.buildings) do
		if b.side == enemySide and b.hp > 0 and b.layer < minLayer then
			minLayer = b.layer
		end
	end
	for _, b in ipairs(m.buildings) do
		if b.side == enemySide and b.hp > 0 and b.layer == minLayer then
			local d = flatDist(u, b)
			if d < bestD then
				best, bestD = b, d
			end
		end
	end
	return best
end

local function step(m, dt)
	for _, u in ipairs(m.units) do
		if u.hp > 0 then
			u.cd -= dt
			local t = pickTarget(m, u)
			if t then
				local ed = effectiveDist(u, t)
				if ed > u.range then
					local dir = Vector3.new(t.pos.X - u.pos.X, 0, t.pos.Z - u.pos.Z).Unit
					local stepLen = math.min(u.speed * dt, ed - u.range + 0.05)
					u.pos += dir * stepLen
					local y = GROUND_Y + u.halfHeight
					u.part.CFrame = CFrame.lookAt(Vector3.new(u.pos.X, y, u.pos.Z), Vector3.new(t.pos.X, y, t.pos.Z))
				elseif u.cd <= 0 then
					u.cd = u.cooldown
					if u.range > 6 then
						shotFx(u, t)
					end
					applyDamage(m, u, t)
				end
			end
		end
	end

	for _, b in ipairs(m.buildings) do
		if b.hp > 0 and b.dmg > 0 then
			b.cd -= dt
			if b.cd <= 0 then
				local best, bestD = nil, math.huge
				for _, u in ipairs(m.units) do
					if u.side ~= b.side and u.hp > 0 then
						local d = effectiveDist(b, u)
						if d <= b.range and d < bestD then
							best, bestD = u, d
						end
					end
				end
				if best then
					b.cd = b.cooldown
					shotFx(b, best)
					applyDamage(m, b, best)
				end
			end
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

local function armyCount(m, side)
	local n = 0
	for _, u in ipairs(m.units) do
		if u.side == side and u.hp > 0 and not u.isMilitia then
			n += 1
		end
	end
	return n
end

local function runBattle(m, armies)
	m.units = {}
	m.lostBuildings = { 0, 0 }
	m.clashLoser = nil
	for side = 1, 2 do
		spawnArmy(m, side, armies[side])
		spawnMilitia(m, side)
	end

	local elapsed = 0
	while elapsed < Config.BattleTime and not m.winner and not m.aborted do
		step(m, SIM_DT)
		local c1, c2 = armyCount(m, 1), armyCount(m, 2)
		if not m.clashLoser then
			if c1 == 0 and c2 > 0 then
				m.clashLoser = 1
			elseif c2 == 0 and c1 > 0 then
				m.clashLoser = 2
			end
		end
		if c1 == 0 and c2 == 0 then
			break
		end
		task.wait(SIM_DT)
		elapsed += SIM_DT
	end

	-- Юниты не переходят в следующий ход
	for _, u in ipairs(m.units) do
		if u.part then
			u.part:Destroy()
			u.part = nil
		end
	end
	m.units = {}
end

------------------------------------------------------------------
-- Драфт: проверка армии игрока и бот
------------------------------------------------------------------
local function validateDraft(draft, gold, turn)
	local army, spent, legends = {}, 0, 0
	if typeof(draft) ~= "table" then
		return army, 0
	end
	for _, item in ipairs(draft) do
		if #army >= Config.ArmySlots then
			break
		end
		if typeof(item) == "table" then
			local cls = Config.Classes[item.class]
			local rank = Config.Ranks[item.rank]
			local row = tonumber(item.row)
			if cls and rank and row and (row == 1 or row == 2 or row == 3) and rank.unlockTurn <= turn then
				local legendBlocked = rank.maxPerArmy and legends >= rank.maxPerArmy
				if not legendBlocked and spent + rank.cost <= gold then
					spent += rank.cost
					if rank.maxPerArmy then
						legends += 1
					end
					table.insert(army, { class = item.class, rank = item.rank, row = row })
				end
			end
		end
	end
	return army, spent
end

-- Кто бьёт данный класс
local COUNTER_OF = { Spear = "Archer", Cavalry = "Spear", Archer = "Cavalry" }
local DEFAULT_ROW = { Spear = 1, Cavalry = 1, Archer = 3, Siege = 3 }

local function botDraft(m)
	local gold = m.gold[2]
	local army, spent, legends = {}, 0, 0

	-- Наполовину контрит основной класс прошлой армии игрока
	local favored = nil
	local counts = {}
	for _, it in ipairs(m.lastArmy[1]) do
		if it.class ~= "Siege" then
			counts[it.class] = (counts[it.class] or 0) + 1
		end
	end
	local bestCount = 0
	for class, n in pairs(counts) do
		if n > bestCount then
			bestCount = n
			favored = COUNTER_OF[class]
		end
	end

	for _ = 1, 50 do
		if #army >= Config.ArmySlots then
			break
		end
		local options = {}
		for r, rk in ipairs(Config.Ranks) do
			local blocked = rk.maxPerArmy and legends >= rk.maxPerArmy
			if rk.unlockTurn <= m.turn and spent + rk.cost <= gold and not blocked then
				table.insert(options, r)
			end
		end
		if #options == 0 then
			break
		end
		local r = options[#options]
		if math.random() < 0.4 then
			r = options[math.random(#options)]
		end
		local class
		if favored and math.random() < 0.5 then
			class = favored
		else
			class = Config.ClassOrder[math.random(#Config.ClassOrder)]
		end
		spent += Config.Ranks[r].cost
		if Config.Ranks[r].maxPerArmy then
			legends += 1
		end
		table.insert(army, { class = class, rank = r, row = DEFAULT_ROW[class] })
	end
	return army, spent
end

------------------------------------------------------------------
-- Матч
------------------------------------------------------------------
local function buildingHp(m, side)
	local hp, maxHp = 0, 0
	for _, b in ipairs(m.buildings) do
		if b.side == side then
			hp += math.max(b.hp, 0)
			maxHp += b.maxHp
		end
	end
	return hp, maxHp
end

local function sendState(m)
	local myHp, myMax = buildingHp(m, 1)
	local enHp, enMax = buildingHp(m, 2)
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
		winner = m.winner,
	})
end

local function runMatch(player)
	local m = {
		player = player,
		units = {},
		buildings = {},
		gold = { 0, 0 },
		carry = { 0, 0 },
		bonus = { 0, 0 },
		lastArmy = { {}, {} },
		lastStandUsed = { false, false },
		lostBuildings = { 0, 0 },
		turn = 0,
		phase = "prep",
		message = "",
	}
	currentMatch = m
	resetArena()
	buildBase(m, 1)
	buildBase(m, 2)

	for turn = 1, Config.MaxTurns do
		if m.aborted then
			break
		end
		m.turn = turn
		for side = 1, 2 do
			m.gold[side] = math.min(m.carry[side], Config.CarryMax) + Config.Budget(turn) + m.bonus[side]
			m.bonus[side] = 0
		end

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

		local pArmy, pSpent = validateDraft(m.playerDraft or {}, m.gold[1], turn)
		local bArmy, bSpent = botDraft(m)
		m.carry = { m.gold[1] - pSpent, m.gold[2] - bSpent }

		-- Бой
		m.phase = "battle"
		m.message = "Ход " .. turn .. ": бой!"
		sendState(m)
		runBattle(m, { pArmy, bArmy })
		m.lastArmy = { pArmy, bArmy }
		if m.aborted or m.winner then
			break
		end

		-- Камбэк-бонусы на следующий ход
		for side = 1, 2 do
			if m.clashLoser == side then
				m.bonus[side] += Config.LostClashBonus
			end
			m.bonus[side] += m.lostBuildings[side] * Config.LostBuildingBonus
		end

		local clash = "Столкновение: ничья."
		if m.clashLoser == 2 then
			clash = "Вы выиграли столкновение."
		elseif m.clashLoser == 1 then
			clash = "Вы проиграли столкновение (+" .. Config.LostClashBonus .. " золота)."
		end
		m.message = clash .. " Потеряно построек: ваших " .. m.lostBuildings[1] .. ", вражеских " .. m.lostBuildings[2] .. "."
	end

	if not m.aborted then
		if not m.winner then
			local a = buildingHp(m, 1)
			local b = buildingHp(m, 2)
			if a > b then
				m.winner = 1
			elseif b > a then
				m.winner = 2
			else
				m.winner = 0
			end
		end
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
