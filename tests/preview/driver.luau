-- Сценарии для рендера. SCENARIO задаёт render.py.
local Config = require("Config")
local Visuals = require("Visuals")
local Sim = require("BattleSim").new(Config)

-- Сценарий можно запустить за расу: render.py castle@Deepforge (обе стороны) или battle@Bone+Tusk (синие+красные).
local RACE1, RACE2 = nil, nil
if RACE then
	RACE1, RACE2 = string.match(RACE, "^(%w+)%+(%w+)$")
	RACE1 = RACE1 or RACE
	RACE2 = RACE2 or RACE
end

local function applyRace()
	if RACE then
		Visuals.setRaces(RACE1, RACE2)
	end
end

local function buildMatch()
	local folder = Instance.new("Folder")
	folder.Parent = workspace
	local m = Sim.newMatch()
	m.onSpawn = function(e)
		if e.kind == "building" then
			Visuals.buildBuilding(e, folder)
		end
	end
	Sim.buildBases(m)
	local gates = Visuals.buildGates(folder)
	return m, gates, folder
end

if SCENARIO == "world" then
	Visuals.buildWorld()
	applyRace()
	local _, gates = buildMatch()
	gates[1][1].root.CFrame = gates[1][1].open
elseif SCENARIO == "castle" then
	Visuals.buildWorld({ nature = false })
	applyRace()
	local m, gates, folder = buildMatch()
	gates[1][3].root.CFrame = gates[1][3].open
end
if SCENARIO == "units" then
	-- Все классы и ранги в ряд на ровной площадке; последний слева — ополченец
	local folder = Instance.new("Folder")
	folder.Parent = workspace
	local ground = Instance.new("Part")
	ground.Size = Vector3.new(90, 1, 40)
	ground.CFrame = CFrame.new(0, -0.5, 0)
	ground.Color = Color3.fromRGB(96, 124, 62)
	ground.Parent = folder
	if RACE then
		Visuals.sideRace = { RACE1, RACE2 }
	end
	local x = -36
	local function put(class, rank, side, militia)
		local cls = Config.Classes[class]
		local s = 1 + Config.RankScale * (rank - 1)
		local e = { class = class, rank = rank, side = side, isMilitia = militia, size = { cls.size[1] * s, cls.size[2] * s, cls.size[3] * s } }
		local cf = CFrame.lookAt(Vector3.new(x, e.size[2] / 2, 0), Vector3.new(x + 0.5, e.size[2] / 2, 1))
		Visuals.buildUnit(e, cf, folder)
		x += cls.size[1] + 2.6
	end
	put("Spear", 1, 1, true)
	for _, class in ipairs(Config.ClassOrder) do
		for rank = 1, 4 do
			put(class, rank, (class == "Archer" or class == "Siege") and 2 or 1, false)
		end
	end
end
if SCENARIO == "lords" then
	-- Повелители четырёх рас на манекенах: синяя сторона, последний красный
	local Lords = require("Lords")
	local folder = Instance.new("Folder")
	folder.Parent = workspace
	local ground = Instance.new("Part")
	ground.Size = Vector3.new(40, 1, 16)
	ground.CFrame = CFrame.new(0, -0.5, 0)
	ground.Color = Color3.fromRGB(120, 116, 108)
	ground.Parent = folder
	for i, race in ipairs({ "Kingdom", "Midnight", "Temple", "Pirates" }) do
		local cf = CFrame.lookAt(Vector3.new(-13.5 + (i - 1) * 9, 0, 0), Vector3.new(-13.5 + (i - 1) * 9 + 0.35, 0, 1))
		Lords.apply(Lords.dummy(folder, cf), race, i == 4 and 2 or 1)
	end
end
if SCENARIO == "battle" then
	-- Настоящий бой: сим играет четыре хода ботами, на карте стоят юниты, руины и открытые ворота.
	-- Заодно это проверка всех вызовов, которыми сервер строит и убирает графику.
	Visuals.buildWorld()
	applyRace()
	local Geo = Visuals.Geo
	local folder = Instance.new("Folder")
	folder.Parent = workspace
	local gates
	local stats = { units = 0, rubble = 0, gates = 0 }
	local function place(e)
		local y = Geo.walkHeight(e.x, e.z) + e.size[2] / 2
		local pos = Vector3.new(e.x, y, e.z)
		return CFrame.lookAt(pos, pos + Vector3.new(e.fx, 0, e.fz))
	end
	local m = Sim.newMatch()
	m.onSpawn = function(e)
		if e.kind == "building" then
			e.part, e.model = Visuals.buildBuilding(e, folder)
		end
		-- юнитов ставим в конце, на тех местах, куда они дошли: в рендере сварка не двигает детали
	end
	m.onKill = function(e)
		if e.model then
			e.model:Destroy()
			e.model = nil
		end
		if e.kind == "building" and e.btype ~= "Citadel" then
			Visuals.buildRubble(e, folder)
			stats.rubble += 1
		end
	end
	m.onGateOpen = function(side, lane)
		gates[side][lane].root.CFrame = gates[side][lane].open
		stats.gates += 1
	end
	Sim.buildBases(m)
	gates = Visuals.buildGates(folder)
	local STOP_TURN, STOP_TIME = 4, 14
	for turn = 1, STOP_TURN do
		Sim.beginTurn(m, turn)
		local a1, s1 = Sim.botDraft(m, 1)
		local a2, s2 = Sim.botDraft(m, 2)
		Sim.setCarry(m, 1, s1)
		Sim.setCarry(m, 2, s2)
		Sim.startBattle(m, { a1, a2 })
		local t, done = 0, false
		local limit = (turn == STOP_TURN) and STOP_TIME or Config.BattleTime
		while t < limit and not done do
			done = Sim.step(m, 0.1)
			t += 0.1
		end
		if turn < STOP_TURN then
			Sim.endBattle(m)
		end
	end
	for _, e in ipairs(m.units) do
		if e.hp > 0 then
			e.part, e.model = Visuals.buildUnit(e, place(e), folder)
			stats.units += 1
			print(string.format("-- юнит %s %d сторона %d: x=%.0f z=%.0f", e.class, e.rank, e.side, e.x, e.z))
		end
	end
	print(string.format("-- бой: юнитов построено %d, руин %d, ворот открыто %d", stats.units, stats.rubble, stats.gates))
end
__DUMP()
