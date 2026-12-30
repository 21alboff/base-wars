-- Script "BattleServer" -> ServerScriptService
-- Бой «база на базу», режим «Главнокомандующий»: 5 ходов, армия выходит волнами на три линии,
-- на каждой линии пара внешних башен, пара привратных и ворота. Герой фармит кэмпы и сдаёт золото в казну.
-- Вся логика боя лежит в Shared.BattleSim, здесь только графика, ходы и связь с клиентом.
-- Один игрок играет против бота, два игрока — друг против друга. Арена одна на сервер: в опубликованной
-- игре каждый матч уходит на свой сервер-комнату (Server.Rooms), а этот сервер служит лобби.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Sim = require(Shared:WaitForChild("BattleSim")).new(Config)
local Races = require(Shared:WaitForChild("Races"))
local Army = require(Shared:WaitForChild("Army")).new(Config)
local ArmyPower = require(Shared:WaitForChild("ArmyPower"))
local ArmyAdvice = require(Shared:WaitForChild("ArmyAdvice"))
local GateLift = require(Shared:WaitForChild("GateLift"))
local Visuals = require(script.Parent:WaitForChild("Visuals"))
local Rooms = require(script.Parent:WaitForChild("Rooms")) -- каждый матч на своём сервере
Visuals.buildLobby(Rooms.isMatchServer()) -- до всего остального: игрок, вошедший первым, должен появиться в лобби, а не на поле боя
local Profiles = require(script.Parent:WaitForChild("Profiles")) -- сохранение прогресса: итоги матчей в статистику
local Heroes = require(script.Parent:WaitForChild("Heroes"))
local LaneDefense = require(script.Parent:WaitForChild("LaneDefense"))
local BotHero = require(script.Parent:WaitForChild("BotHero"))
local Ground = require(script.Parent:WaitForChild("Ground")) -- настоящая высота земли
local Modes = require(Shared:WaitForChild("Modes"))
local PlayerStats = require(Shared:WaitForChild("PlayerStats")) -- статистика игрока: цифры матча в профиль
local Parties = require(Shared:WaitForChild("Parties")) -- группы друзей в лобби
-- Этот сервер — комната одного матча (а не лобби): клиенты прячут выбор режима, лобби-арки не нужны
local ROOM = Rooms.isMatchServer()
workspace:SetAttribute("MatchRoom", ROOM or nil)
local Cosmetics = require(script.Parent:WaitForChild("Cosmetics")) -- знамёна игроков у алтарей (награды между матчами)
local LDC = Config.LaneDefense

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
local ArmyChoiceEvent = makeRemote("ArmyChoice") -- клиент -> сервер: номер варианта нового уровня армии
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
local HornEvent = makeRemote("Horn") -- клиент -> сервер: протрубить в Рог последнего рубежа
local LeaveCannonEvent = makeRemote("LeaveCannon") -- клиент -> сервер: встать из-за пушки (кнопка, прыжок)
local MatchIntro = require(script.Parent:WaitForChild("MatchIntro")) -- заставка в начале матча (событие Intro создаёт сам)
-- сервер -> клиент: раз в секунду сила обеих армий, башни, кэмпы, герои и точки бойцов для мини-карты
-- (пачка Shared.ArmyPower.pack, ~0,6 КБ на 200 бойцов). Обычное событие: пачка бывает больше 900 байт.
local IntelEvent = makeRemote("Intel")
local INTEL_EVERY = 1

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

-- Команды матча: m.teams[side] — люди стороны (в «2 на 2» их двое), m.slots[side] — сколько героев
-- на стороне (свободные места занимают боты). m.players[side] — первый человек стороны или nil:
-- по нему код решает «на этой стороне люди или бот», выбирает расу замка и героя для мини-карты.
local function teamOf(m, side)
	return (m.teams and m.teams[side]) or {}
end

local function syncCaptains(m)
	m.players = { teamOf(m, 1)[1], teamOf(m, 2)[1] }
end

-- На какой стороне игрок в матче m (nil — не в матче)
local function teamSide(m, player)
	for side = 1, 2 do
		for _, p in ipairs(teamOf(m, side)) do
			if p == player then
				return side
			end
		end
	end
	return nil
end

-- Все люди матча
local function everyone(m)
	local list = {}
	for side = 1, 2 do
		for _, p in ipairs(teamOf(m, side)) do
			table.insert(list, p)
		end
	end
	return list
end

-- Мир (рельеф, природа, замки) строится один раз при запуске сервера
local worldReady = false
local worldError = nil
local WORLD_FAILED = "Не удалось построить мир. Перезайдите в игру."
task.spawn(function()
	local ok, err = pcall(Visuals.buildWorld)
	if ok then
		worldReady = true
		Ground.worldBuilt()
	else
		worldError = tostring(err)
		warn("Не удалось построить мир: " .. worldError)
	end
end)

-- Страховка: герой появился вне замка-лобби, хотя он не в матче, не в своём замке и не на Арене
-- (вошёл раньше точки появления или запустил Studio кнопкой «Play Here»). Возвращаем его во двор.
local function bringToLobby(player, character)
	local function lost()
		local root = character:FindFirstChild("HumanoidRootPart")
		return player.Character == character and root ~= nil and player:GetAttribute("MatchSide") == nil
			and player:GetAttribute("InHomeBase") == nil and player:GetAttribute("InTrials") == nil
			and not Visuals.inLobby(root.Position)
	end
	if not character:WaitForChild("HumanoidRootPart", 60) then -- аватар может грузиться долго (отчёт dot 125)
		return
	end
	-- Roblox ставит героя на точку появления не сразу, поэтому смотрим несколько раз
	for _, pause in ipairs({ 0.1, 0.9, 2 }) do
		task.wait(pause)
		local spawn = workspace:FindFirstChild("LobbySpawn")
		if spawn and lost() then
			Heroes.teleport(player, spawn.CFrame + Vector3.new(0, 4, 0), lost)
		end
	end
end
local function watchSpawn(player)
	player.CharacterAdded:Connect(function(character)
		bringToLobby(player, character)
	end)
	if player.Character then
		task.spawn(bringToLobby, player, player.Character)
	end
end
Players.PlayerAdded:Connect(watchSpawn)
for _, p in ipairs(Players:GetPlayers()) do
	watchSpawn(p)
end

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
	gui.Name = "HealthBar"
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
	bg.Name = "Back"
	bg.Size = UDim2.new(1, 0, 0, 6)
	bg.Position = UDim2.new(0, 0, 1, -6)
	bg.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
	bg.BorderSizePixel = 0
	bg.Parent = gui

	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.Name = "Fill"
	fill.BackgroundColor3 = Color3.fromRGB(80, 220, 90)
	fill.BorderSizePixel = 0
	fill.Parent = bg
	CollectionService:AddTag(gui, "HealthBar") -- плавный спад и цвета рисует клиент (ArmyBars)

	return fill
end

local function partCFrame(e)
	-- покачивание на ходу, шаг и удары рисует клиент (BattleFX), сервер двигает только корень модели
	local x, z = e.x, e.z
	if e.kind == "unit" then
		x, z = Sim.viewPoint(e)
	end
	local pos = Vector3.new(x, Ground.y(x, z) + e.size[2] / 2, z)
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

local unitByModel = setmetatable({}, { __mode = "k" }) -- модель солдата -> сущность боя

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
		-- герой может бить солдат мечом и способностями: модель знает свою сторону и сущность боя
		if e.model then
			e.model:SetAttribute("Soldier", true)
			e.model:SetAttribute("Side", e.side)
			if not e.model.PrimaryPart and e.part and e.part:IsDescendantOf(e.model) then
				e.model.PrimaryPart = e.part
			end
			if e.part then
				e.part.CanQuery = true -- удар героя находит солдата по его невидимой коробке
			end
			unitByModel[e.model] = e
		end
	end
	-- у тяжёлых и гигантов модель выше «коробки» бойца: полоска висит над рогами, а не на груди
	local top = e.kind ~= "building" and e.model and e.model:GetAttribute("Top") or 0
	e.bar = makeHealthBar(e.part, math.max(e.size[2] / 2 + 2, top - e.size[2] / 2 + 0.8), labelText)
end

-- Боец в берсерке: от него летят красные искры. Дальше порога клиент их прячет вместе с моделью.
local function markBerserk(e)
	local holder = e.model and e.model.PrimaryPart
	if not holder or holder:FindFirstChild("Berserk") then
		return
	end
	local pe = Instance.new("ParticleEmitter")
	pe.Name = "Berserk"
	pe.Color = ColorSequence.new(Color3.fromRGB(255, 60, 40))
	pe.LightEmission = 0.8
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(1, 0) })
	pe.Lifetime = NumberRange.new(0.6, 0.9)
	pe.Speed = NumberRange.new(2, 4)
	pe.SpreadAngle = Vector2.new(35, 35)
	pe.Rate = 12 -- при 4 искр не видно уже с 17 стадов (проверка в Studio)
	pe.Parent = holder
end

local function berserkSparks(m)
	if Sim.berserk(m.turn) then
		for _, u in ipairs(m.units) do
			markBerserk(u)
		end
	end
end

-- Бойцы последнего решения армии: подпись золотая, чтобы игрок видел в бою, что дал его выбор
local FRESH = Color3.fromRGB(255, 214, 110)
local function markFresh(m)
	for _, u in ipairs(m.units) do
		if u.fresh and u.part then
			u.fresh = nil
			local gui = u.part:FindFirstChildOfClass("BillboardGui")
			local label = gui and gui:FindFirstChildOfClass("TextLabel")
			if label and m.players[u.side] then -- бойцов бота не красим: золотые — всегда чьё-то решение
				label.TextColor3 = FRESH
			end
		end
	end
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
		Debris:AddItem(e.model, Config.Army.corpseTime[e.class] or 1.1)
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
		GateLift.play(gate.root.Parent, true, GATE_TWEEN)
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
		src = a.kind == "building" and "tower" or nil, -- src: башенный выстрел озвучивает Audio (TowerShot)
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
		fx({ k = "stand", pos = citadel.part.Position - Vector3.new(0, citadel.size[2] / 2, 0), radius = Config.LastStandRadius, src = "citadel" })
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
			local x, z = Sim.viewPoint(u)
			local y = Ground.y(x, z) + u.size[2] / 2
			local yaw = math.atan2(-u.fx, -u.fz) -- перед модели смотрит в -Z
			local key = q16(x) .. ":" .. q16(y) .. ":" .. q16(z) .. ":" .. math.floor(yaw * 1000)
			if keyframe or key ~= u.sentKey then
				u.sentKey = key
				table.insert(list, { u.unitId, x, y, z, yaw })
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

-- Рог последнего рубежа у игрока: открыт ли и когда готов. Кнопку рисует клиент (HornUI).
-- Сообщения боя. m.messages[side] — текущая строка стороны, каждая запись в неё попадает и в m.news[side]:
-- { n = номер, text, at }. По номеру клиент видит и повтор того же текста, и два сообщения между отправками
-- состояния (отчёт dot 248). Таблица-посредник пустая, поэтому __newindex срабатывает на каждую запись.
local NEWS_KEEP, NEWS_AGE = 4, 10
local function battleMessages(m)
	local now, count = {}, { 0, 0 }
	m.news = { {}, {} }
	return setmetatable({}, {
		__index = now,
		__newindex = function(_, side, text)
			now[side] = text
			if text == nil then
				return
			end
			count[side] += 1
			local list = m.news[side]
			table.insert(list, { n = count[side], text = text, at = os.clock() })
			if #list > NEWS_KEEP then
				table.remove(list, 1)
			end
		end,
	})
end

-- Новости стороны для игрока: свежие и всегда последняя, чтобы вернувшийся в матч не получал старые пачкой.
-- Общую строку, вместо которой у игрока личный совет, заменяет совет.
local function newsFor(m, player, side)
	local list = m.news and m.news[side]
	if not list then
		return nil
	end
	local own, out = m.advice and m.advice[player], {}
	for i, item in ipairs(list) do
		if i == #list or os.clock() - item.at <= NEWS_AGE then
			table.insert(out, { n = item.n, text = own and own.n == item.n and own.text or item.text })
		end
	end
	return out
end

local function hornAttributes(m, player, side)
	local ready = Sim.hornReadyAt(m, side, player:GetAttribute("MatchSlot"))
	player:SetAttribute("HornOpen", Sim.hornOpen(m, side) or nil)
	player:SetAttribute("CD_Horn", ready > 0 and ready or nil)
end

-- Состояние уходит каждому игроку со своей точки зрения: «моё» и «вражеское».
-- Ворота, открывшиеся с прошлой отправки, — одним сообщением на сторону: по сообщению на линию
-- не помещалось бы в очередь клиента, и одно пропадало (отчёт dot 263)
local function gateNews(m)
	local fell = m.gatesFell
	m.gatesFell = nil
	if not fell or m.phase == "ended" then
		return
	end
	local function names(lanes, viewer) -- названия линий так, как их видит сторона viewer, сверху вниз
		local places, out = {}, {}
		for _, lane in ipairs(lanes) do
			table.insert(places, Config.lanePlace(lane, viewer))
		end
		table.sort(places)
		for i, place in ipairs(places) do
			out[i] = Config.LaneNames[place]
		end
		return table.concat(out, ", ")
	end
	for side = 1, 2 do
		if #fell[side] > 0 then
			m.messages[side] = names(fell[side], side) .. ": ваши ворота открыты! Защищайте Цитадель."
			m.messages[3 - side] = names(fell[side], 3 - side) .. ": ворота врага открыты. Армия идёт к Цитадели."
		end
	end
end

local function sendState(m)
	if not m.built then
		return -- мир ждёт постройки или идёт заставка: ни баз, ни башен ещё нет, рассылать нечего
	end
	gateNews(m)
	local now = os.clock()
	local timeLeft = 0
	if m.deadline then
		timeLeft = math.max(0, m.deadline - now)
	end
	for _, player in ipairs(everyone(m)) do
		local side = teamSide(m, player)
		do
			local enemy = 3 - side
			local myHp, myMax = Sim.buildingHp(m, side)
			local enHp, enMax = Sim.buildingHp(m, enemy)
			local result = nil
			if m.winner then
				result = (m.winner == 0 and "draw") or (m.winner == side and "win") or "lose"
			end
			local army = m.armies and m.armies[side]
			local enemyArmy = m.armies and m.armies[enemy]
			local choice = army and Army.choiceInfo(army, now)
			if choice then
				choice.myVote = army.choice.votes[player]
				-- 2 на 2: что выбрал напарник и кто сколько сдал — этим решается спор (Army.winningOption)
				for _, p in ipairs(teamOf(m, side)) do
					if p ~= player then
						choice.myGiven = Army.givenBy(army, player)
						choice.mate = { vote = army.choice.votes[p], given = Army.givenBy(army, p) }
					end
				end
			end
			hornAttributes(m, player, side)
			StateEvent:FireClient(player, {
				phase = m.phase,
				matchId = m.id,
				side = side,
				myRace = m.races[side],
				enemyRace = m.races[enemy],
				vsBot = m.players[enemy] == nil,
				lesson = m.botDifficulty == "tutorial" or nil, -- учебный бой: в комнате клиент не помнит, что вошёл в портал
				-- что сделал сам игрок за матч: золото в казну и принятые решения армии. По ним урок засчитывает шаги
				gave = m.statGold and m.statGold[player.UserId] or 0,
				votes = m.votes and m.votes[player.UserId] or 0,
				camps = m.statCamps and m.statCamps[player.UserId] or 0, -- лагеря, за которые он получил долю
				allies = (function()
					-- напарники по стороне (в «2 на 2» и «2 против 2 ботов»)
					local names = {}
					for _, p in ipairs(teamOf(m, side)) do
						if p ~= player then
							table.insert(names, p.DisplayName)
						end
					end
					-- место недошедшего или вышедшего напарника: постоянная метка, а не разовое сообщение (отчёт dot 83)
					for _ = #teamOf(m, side) + 1, (m.slots and m.slots[side] or 1) do
						table.insert(names, "бот вместо игрока")
					end
					return #names > 0 and names or nil
				end)(),
				-- у соперников-людей кого-то заменяет бот
				-- (и когда ушли все соперники: сторона начинала с людьми — отчёт dot 91)
				enemyStandIn = m.humanSides and m.humanSides[enemy] and #teamOf(m, enemy) < (m.slots and m.slots[enemy] or 1) or nil,
				-- сложность бота — только у стороны, где людей нет и не было; после замены подпись не остаётся
				botLevel = not (m.humanSides and m.humanSides[enemy]) and not m.players[enemy] and m.botSides and m.botSides[enemy]
					and Config.Bot.levels[m.botSides[enemy]].name or nil,
				turn = m.turn,
				maxTurns = Config.Army.turns,
				berserk = Sim.berserk(m.turn) ~= nil or nil, -- метка у номера хода: её видит и тот, кто вернулся позже сообщения
				wave = m.waveInTurn,
				waves = m.wavesInTurn,
				timeLeft = timeLeft,
				message = m.advice and m.advice[player] and m.advice[player].instead == m.messages[side] and m.advice[player].text or m.messages[side],
				news = newsFor(m, player, side), -- последние сообщения по порядку: message хранит только одно
				myHp = myHp,
				myMaxHp = myMax,
				enemyHp = enHp,
				enemyMaxHp = enMax,
				myTowers = towerState(m, side),
				enemyTowers = towerState(m, enemy),
				army = army and {
					level = army.level,
					treasury = math.floor(army.treasury),
					nextPrice = Army.nextPrice(army),
					power = Army.multiplier(army),
					choice = choice,
					picks = army.picks,
					pickLine = ArmyAdvice.packPicks(army.picks, army.level),
				} or nil,
				enemyArmyLevel = enemyArmy and enemyArmy.level or nil,
				-- состав армии врага: он и так объявлен сообщением при каждом его новом уровне
				enemyPickLine = enemyArmy and ArmyAdvice.packPicks(enemyArmy.picks, enemyArmy.level) or nil,
				result = result,
			})
		end
	end
end

-- Сводка для мини-карты и полосы силы. Туман войны: каждая сторона получает свою пачку, в которой
-- чужие бойцы, герои и состояние чужих лагерей есть, только если они в обзоре её бойцов, героев,
-- живых башен или замка (Shared.ArmyPower.forSide). Скрытые позиции до клиента не доходят.
local campSpots = nil -- { { сторона, x, z } } в порядке Creeps.campList
local function sendIntel(m)
	local sc = m.scales
	local power = ArmyPower.compute(m.units, sc and { Sim.edge(sc[1], sc[2]), Sim.edge(sc[2], sc[1]) })
	local towers, towerSpots = { {}, {} }, { {}, {} }
	for side = 1, 2 do
		for lane = 1, 3 do
			local alive = {}
			for i, t in ipairs(m.towers[side][lane] or {}) do
				alive[i] = t.hp > 0
				table.insert(towerSpots[side], { t.x, t.z, t.hp > 0 })
			end
			towers[side][lane] = alive
		end
	end
	local Creeps = Heroes.Creeps
	local list = Creeps.campList()
	if not campSpots or #campSpots ~= #list then
		campSpots = {}
		for i, camp in ipairs(list) do
			campSpots[i] = { camp.side, camp.center.X, camp.center.Z }
		end
	end
	local camps = {}
	for i, camp in ipairs(list) do
		camps[i] = #Creeps.aliveIn(camp) > 0
	end
	-- герои: люди обеих сторон (в «2 на 2» по двое) и боты
	local heroes, owners = {}, {}
	for side = 1, 2 do
		for _, p in ipairs(teamOf(m, side)) do
			local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
			local hum = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
			if root and hum and hum.Health > 0 then -- мёртвый герой не даёт обзора и не виден на карте
				table.insert(heroes, { side, root.Position.X, root.Position.Z })
				owners[#heroes] = p
			end
		end
		for _, pos in ipairs(BotHero.positions(side)) do
			table.insert(heroes, { side, pos.X, pos.Z })
		end
	end
	local world = { units = m.units, heroes = heroes, towers = towerSpots, camps = campSpots }
	for side = 1, 2 do
		local team = teamOf(m, side)
		if #team > 0 then
			local view = ArmyPower.forSide(side, world, Config.Map)
			local campState = {}
			for i, known in ipairs(view.campsKnown) do
				campState[i] = known and camps[i] or false
			end
			for _, p in ipairs(team) do
				local mine = {}
				for _, h in ipairs(view.heroes) do
					local idx = table.find(heroes, h)
					table.insert(mine, { h[1], h[2], h[3], idx and owners[idx] == p })
				end
				IntelEvent:FireClient(p, ArmyPower.pack({
					total = power.total,
					lanes = power.lanes,
					towers = towers,
					camps = campState,
					campsKnown = view.campsKnown,
					heroes = mine,
					units = view.units,
				}, Config.Map.HalfX, Config.Map.HalfZ), m.id) -- номер матча: клиент отбросит сводку чужого матча
			end
		end
	end
end

local function setMessage(m, text)
	m.messages = m.messages or battleMessages(m)
	m.messages[1], m.messages[2] = text, text
end

-- Кто из живых игроков выбирает уровень армии этой стороны
local function votersOf(m, side)
	local list = {}
	for _, p in ipairs(teamOf(m, side)) do
		table.insert(list, p)
	end
	return list
end

-- Выборы уровня армии: открываем, когда хватает золота; бот выбирает сразу, игрок — за отведённое время.
-- Возвращает true, если что-то поменялось и клиентам нужно новое состояние.
-- Уровень сложности бота на стороне side (nil — там игрок)
local function botDef(m, side)
	local d = not m.players[side] and m.botSides and m.botSides[side]
	return d and Config.Bot.levels[d] or nil
end

-- Доход казны стороны: учебный бот получает меньше (Config.Bot.levels.tutorial.incomeMult)
local function income(m, side, amount)
	local def = botDef(m, side)
	return math.floor(amount * (def and def.incomeMult or 1) + 0.5)
end

local function processArmy(m)
	local changed = false
	local now = os.clock()
	-- Боты отвечают на шкалы врага до этого шага. Иначе из двух решений в один миг синие ходили первыми, а красные
	-- уже знали их ответ: два сложных бота играли 0 : 30.
	local seen = { Army.scales(m.armies[1]), Army.scales(m.armies[2]) }
	for side = 1, 2 do
		local st = m.armies[side]
		local def = botDef(m, side)
		-- учебный бот до armyFromTurn хода не берёт уровни армии, а с afterEnemy ждёт ещё и первого бойца
		-- игрока (армия соперника 2 уровня): новичок успевает понять казну, потом бот растёт и давит башню
		local wait = def and def.armyFromTurn and (m.turn or 1) < def.armyFromTurn
		if def and def.afterEnemy and m.armies[3 - side].level < 2 and (m.turn or 1) < def.afterEnemy then
			wait = true
		end
		-- maxLead, noLeadBehind — бот не уходит вперёд больше чем на столько уровней армии: слабо фармящий игрок не проигрывает за 10 минут
		local function ahead()
			return Army.tooFarAhead(def, st, m.armies[3 - side])
		end
		-- люди вышли при открытом выборе: бот на их месте этот уровень тоже ждёт. Золото за него ещё в казне
		if st.choice and def and not m.players[side] and ahead() then
			st.choice = nil
			changed = true
		end
		for _ = 1, 9 do -- запасы казны могут хватить на несколько уровней подряд
			if not wait and not ahead() and Army.tryOpenChoice(st, now) then
				changed = true
			end
			-- за сторону без людей решает бот, и тогда, когда последний игрок вышел при открытом выборе
			if st.choice and not m.players[side] and st.choice.votes.bot == nil then
				Army.vote(st, "bot", BotHero.pick(m, side, st.choice.level, seen[3 - side]) or Army.botPick(st))
			end
			local voters = votersOf(m, side)
			local dispute = Army.dispute(st, voters)
			local picked = Army.resolve(st, now, voters)
			if not picked then
				break
			end
			changed = true
			local opt = Config.Army.levels[st.level].options[picked]
			local text = string.format("Армия получила %d уровень: %s.", st.level, opt.name)
			m.scales = { Army.scales(m.armies[1]), Army.scales(m.armies[2]) } -- очки действуют сразу на всю армию
			local points = m.scales[side][opt.scale]
			if m.players[side] and dispute then
				-- напарники выбрали разное: сказать, почему взяли это решение
				m.messages[side] = text .. (dispute.who
					and string.format(" Голоса разошлись, решает больший вклад: %s, %s против %s.", dispute.who.DisplayName, ArmyAdvice.gold(dispute.given), ArmyAdvice.gold(dispute.other))
					or " Голоса разошлись, вклад равный: взяли карточку левее.")
			elseif m.players[side] then
				m.messages[side] = string.format("%s %s: теперь %d.", text, ArmyAdvice.SCALES[opt.scale].name, points)
			end
			local enemy = 3 - side
			if m.players[enemy] then
				m.messages[enemy] = string.format("Армия врага: %d уровень. %s: теперь %d.", st.level, ArmyAdvice.SCALES[opt.scale].name, points)
			end
		end
	end
	return changed
end

-- Бой идёт seconds секунд: шаги симуляции, графика, выборы армии. Прерывается при победе или выходе.
-- Бой идёт по настоящим часам: таймер на экране (m.deadline) и бой кончаются вместе.
-- Раньше каждый шаг ждал task.wait(SIM_DT) и ещё время на сам расчёт, и при нагрузке минута волны
-- растягивалась до трёх: в живом тесте «последняя волна хода, 0 с» висела около двух минут.
-- Теперь за кадр делаем столько шагов по SIM_DT, сколько прошло времени (не больше MAX_STEPS, чтобы не захлебнуться).
-- Короткую просадку (до MAX_DEBT секунд) бой потом догоняет по MAX_STEPS шагов за кадр, а не теряет.
local MAX_STEPS = 8
local MAX_DEBT = 1.5
-- Герой в матче, но не на поле боя (в лобби или где-то рядом с ним): перенос к алтарю отменился, потому что за время подгрузки мира
-- сменился ход или открылись ворота (отчёт dot 125). Переносим снова, пока не встанет у алтаря.
local function onField(p)
	return math.abs(p.X) <= Config.Map.HalfX + 40 and math.abs(p.Z) <= Config.Map.HalfZ + 40 -- невидимые стены стоят на +26
end
local function fetchToField(m)
	for side = 1, 2 do
		for _, p in ipairs(teamOf(m, side)) do
			local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
			if root and not p:GetAttribute("Teleporting") and not onField(root.Position) then
				Heroes.sendToAltar(p) -- мёртвых и вышедших из матча он пропускает сам
			end
		end
	end
end

local function runFor(m, seconds)
	local start = os.clock()
	local last = start
	-- остаток времени меньше шага переносится в следующий вызов: на границе волн бой не теряет хвост (отчёт dot 85)
	local acc, sinceState, sincePrune, sinceIntel = m.simAcc or 0, 0, 0, INTEL_EVERY
	while os.clock() - start < seconds and not m.aborted and not m.winner do
		local now = os.clock()
		local dt = now - last
		last = now
		acc += dt
		local steps = 0
		while Sim.stepDue(acc, SIM_DT) and steps < MAX_STEPS and not m.winner do
			Sim.step(m, SIM_DT)
			LaneDefense.tick(m)
			BotHero.tick(m, SIM_DT)
			acc -= SIM_DT
			steps += 1
		end
		if steps == MAX_STEPS then
			acc = math.min(acc, MAX_DEBT) -- долгая просадка: дальше бой чуть замедляется, а не копит долг
		end
		if steps > 0 then
			syncVisuals(m)
			flushFx()
		end
		local changed = processArmy(m) or m.dirty
		m.dirty = false
		sinceState += dt
		sincePrune += dt
		if sincePrune >= 5 then
			sincePrune = 0
			Sim.prune(m)
		end
		sinceIntel += dt
		if sinceIntel >= INTEL_EVERY then
			sinceIntel = 0
			fetchToField(m)
			local ok, err = pcall(sendIntel, m)
			if not ok then
				warn("Сводка для мини-карты: " .. tostring(err))
			end
		end
		if changed or sinceState >= 2 then
			sinceState = 0
			sendState(m)
		end
		task.wait(SIM_DT / 2)
	end
	-- последний отрезок до дедлайна (проснулись позже него) тоже идёт в остаток, а не теряется (отчёт dot 97)
	acc += math.max(0, math.min(os.clock(), start + seconds) - last)
	-- граница волн: долг этого отрезка доигрываем здесь, до выхода новой волны, а дальше переносим
	-- только дробную часть шага (отчёт dot 105)
	local tail = 0
	acc = math.min(acc, MAX_DEBT)
	while Sim.stepDue(acc, SIM_DT) and tail < 2 * MAX_STEPS and not m.winner and not m.aborted do
		Sim.step(m, SIM_DT)
		LaneDefense.tick(m)
		BotHero.tick(m, SIM_DT)
		acc -= SIM_DT
		tail += 1
	end
	if tail > 0 then
		syncVisuals(m)
		flushFx()
	end
	m.simAcc = math.clamp(acc, 0, SIM_DT) -- и короткий вызов без шагов, и долг после задержки доживают до следующего (отчёт dot 91)
end

local function spawnWaves(m)
	m.waveIndex += 1
	-- кто выходит первым, меняется каждую волну: в зеркальном матче ни одна сторона не получает перевеса
	for _, side in ipairs(m.waveIndex % 2 == 1 and { 1, 2 } or { 2, 1 }) do
		local st = m.armies[side]
		if (Config.Army.waveIncome or 0) > 0 then
			Army.deposit(st, income(m, side, Config.Army.waveIncome))
		end
		if not m.players[side] and not BotHero.has(side) then
			Army.deposit(st, Config.Army.botFarmPerWave) -- запасной доход, если герой бота не встал
		end
		processArmy(m)
		Sim.spawnWave(m, side, Army.wave(st, m.waveIndex), Army.multiplier(st), Config.Army.maxAlivePerLane, Army.siegeMult(st))
		Sim.hornWave(m, side)
	end
	-- новый вид бойцов вышел в бой: игрок в лесу и сам может не заметить (отчёт dot 360)
	m.seenUnits = m.seenUnits or { {}, {} }
	for side = 1, 2 do
		local names = ArmyAdvice.arrived(m.units, side, m.seenUnits[side])
		if names and m.players[side] then
			m.messages[side] = "У нас в бою " .. names .. "!"
		end
		if names and m.players[3 - side] then
			m.messages[3 - side] = "У врага в бою " .. names .. "!"
		end
	end
	markFresh(m)
	berserkSparks(m)
end

-- Герой на месте slot стороны side трубит в Рог (игрок кнопкой или бот)
local function blowHorn(m, side, slot)
	if Sim.blowHorn(m, side, slot, workspace:GetServerTimeNow()) then
		return false
	end
	berserkSparks(m) -- защитники Рога выходят между волнами
	m.hornCount = (m.hornCount or 0) + 1
	fx({ k = "horn", side = side, n = m.hornCount }) -- звук Рога у обеих сторон (клиент Audio)
	m.messages[side] = "Рог протрубил! У всех ворот защитники, башни две волны бьют сильнее."
	m.messages[3 - side] = "Враг протрубил в Рог: у всех его ворот защитники, башни сильнее."
	m.dirty = true
	return true
end

-- Бот-соперник занимает сторону side: его герой бегает по лесу, сдаёт золото, сидит за пушкой
local function startBot(m, side, difficulty, slot, hero)
	BotHero.start(m, side, difficulty or m.botDifficulty or Config.Bot.default, {
		Config = Config,
		Sim = Sim,
		Army = Army,
		Geo = Geo,
		LaneDefense = LaneDefense,
		Creeps = Heroes.Creeps,
		horn = function(s, place)
			return currentMatch == m and blowHorn(m, s, place)
		end,
		changed = function()
			m.dirty = true
		end,
	}, slot, hero)
end

-- Что говорит профиль игрока; пока его нет — судим по уроку (как ModeSelect)
local function byProfile(p, ask)
	local data = not Profiles.isBusy(p) and Profiles.get(p) or nil
	if data then
		return ask(data)
	end
	return p:GetAttribute("TutorialDone") ~= true
end

-- Новичок: побед вне урока меньше Config.Bot.easyUntilWins
local function isGreen(p)
	return byProfile(p, function(data)
		return PlayerStats.realWins(data) < Config.Bot.easyUntilWins
	end)
end

-- Все люди стороны side вышли, а против них новичок: за базу доигрывает Лёгкий. Среднего новичок почти не обыгрывает,
-- и бегство соперника делало бой труднее (отчёты dot 463, 464). Иначе nil: сложность обычная.
-- Пока на стороне есть хоть один человек, бот ему напарник, и слабее он не становится.
local function standInLevel(m, side)
	if not (m.humanSides and m.humanSides[side]) or #teamOf(m, side) > 0 then
		return nil
	end
	for _, p in ipairs(teamOf(m, 3 - side)) do
		if isGreen(p) then
			return "easy"
		end
	end
	return nil
end

-- Свободные места стороны занимают боты: в «2 против 2 ботов» у врага два бота, а в «2 на 2»
-- бот встаёт за того, кто не дошёл до комнаты или вышел из матча
-- left — герой только что вышедшего игрока { slot, class, xp, shards }: бот на его месте продолжает им же
local function fillBots(m, side, difficulty, left)
	-- боты встают на свободные места, не занятые людьми (MatchSlot), а не на 1..сколько не хватает:
	-- иначе человек и бот делили бы первое место (отчёт dot 91)
	local per = m.slots and m.slots[side] or 1
	local taken = {}
	for _, p in ipairs(teamOf(m, side)) do
		local s = p:GetAttribute("MatchSlot")
		if s then
			taken[s] = true
		end
	end
	local standIn = standInLevel(m, side)
	if standIn then
		difficulty = standIn
		BotHero.setLevel(m, side, standIn) -- и бот, который был напарником вышедшего
	end
	local need = per - #teamOf(m, side)
	for slot = 1, per do
		if need <= 0 then
			break
		end
		if not taken[slot] then
			need -= 1
		end
		if not taken[slot] and not BotHero.has(side, slot) then
			local ok, err = pcall(startBot, m, side, difficulty, slot, left and left.slot == slot and left or nil)
			if not ok then
				warn("Герой бота не встал, бот получает доход без него: " .. tostring(err))
			end
		end
	end
end

-- Матч «Главнокомандующего» между first и second. Если second нет, за красную базу играет бот.
-- Драфта нет: армия выходит волнами из своих ворот, её состав и силу задаёт уровень армии,
-- а уровень растёт от золота, которое герой сдаёт в казну.
-- Игроки матча, которые ещё на сервере: только их обнуляет Heroes.resetGold (лобби не трогаем)
local function matchHeroes(m)
	local list = {}
	for _, p in ipairs(everyone(m)) do
		if p.Parent == Players then
			table.insert(list, p)
		end
	end
	return list
end

-- Почему ничья: одно слово «Ничья» игроку ничего не объясняло (отчёт dot 366)
local function drawText(m)
	for _, b in ipairs(m.buildings) do
		if b.btype == "Citadel" and b.hp > 0 then
			return "Ничья: силы равны"
		end
	end
	return "Ничья: оба замка пали"
end

-- Итог решённого матча (m.winner) — в профиль игрока: статистика и награды. Возвращает итог для карточки.
local function recordResult(m, p)
	local side = teamSide(m, p)
	local result = (m.winner == 0 and "draw") or (m.winner == side and "win") or "lose"
	-- цифры этого матча для статистики игрока; считает только сервер
	local info = {
		mode = PlayerStats.modeOf(m.profileMode, m.slots and m.slots[1] or 1, m.botDifficulty),
		difficulty = m.botDifficulty,
		race = p:GetAttribute("Race"),
		class = p:GetAttribute("HeroClass"),
		gold = m.statGold[p.UserId] or 0,
		camps = m.statCamps[p.UserId] or 0,
		towers = side and m.statTowers[side] or 0,
		armyLevel = side and m.armies and m.armies[side] and m.armies[side].level or 0,
		seconds = os.clock() - (m.startedAt or os.clock()),
	}
	local out = Profiles.finishMatch(p, result, m.profileMode, m.id, m.botDifficulty == "tutorial" and m.profileMode == "bot", info)
	if out then
		out.matchId = m.id -- карточка прошлого матча не откроется поверх нового (метка MatchId у игрока)
		out.drawText = m.winner == 0 and drawText(m) or nil -- заголовок карточки
	end
	return out
end

local function resultText(m, side)
	return (m.winner == 0 and drawText(m) .. ".") or (m.winner == side and "Победа!") or "Поражение."
end

-- Начало хода: отстающей стороне одна строка, сколько золота до усиления и какой кэмп его даёт
local function adviseBehind(m)
	local hp = {}
	for side = 1, 2 do
		local left, full = Sim.buildingHp(m, side)
		hp[side] = full > 0 and left / full or 0
	end
	for side = 1, 2 do
		local st, foe = m.armies[side], m.armies[3 - side]
		if #m.teams[side] > 0 and not st.choice then
			local camps = {}
			for _, camp in ipairs(Heroes.Creeps.campsOf(side)) do
				if not camp.clearedAt then
					local lv = Config.Creeps.levels[camp.level]
					table.insert(camps, { name = lv.name, gold = camp.gold or lv.gold, rec = lv.rec })
				end
			end
			-- общая строка хода: иначе весь бой висело бы «Передышка». Совет у каждого свой: по его карману
			-- и уровню героя (отчёт dot 242), виден, пока общую строку не сменило другое событие
			local common = "Ход " .. m.turn .. " начался. Бейте зверей в лагерях, с золотом возвращайтесь на базу."
			m.messages[side] = common
			local n = m.news[side][#m.news[side]].n
			local pockets = 0
			for _, p in ipairs(m.teams[side]) do
				pockets += Heroes.pocket(p)
			end
			for _, p in ipairs(m.teams[side]) do
				local text = ArmyAdvice.behind({ level = st.level, enemyLevel = foe.level, hp = hp[side], enemyHp = hp[3 - side],
					treasury = st.treasury, nextPrice = Army.nextPrice(st), pocket = Heroes.pocket(p), matePocket = pockets - Heroes.pocket(p),
					heroLevel = p:GetAttribute("HeroLevel") or 1, camps = camps })
				m.advice[p] = text and { instead = common, n = n, text = text } or nil
			end
		end
	end
end

-- Метка игрока ArenaWait: матч начат, а боя ещё нет: строится карта или замки рас, идёт заставка. Пока она стоит,
-- SkillsUI не открывает окно способности, а вне заставки DraftUI показывает плашку «Строится поле боя» с кнопкой «Выйти».
local function setArenaWait(m, wait_)
	m.arenaWait = wait_
	for _, p in ipairs(everyone(m)) do
		p:SetAttribute("ArenaWait", wait_)
	end
end

local function playMatch(m)
	-- m.players уже задал runMatch: если кто-то успел выйти, его место занято ботом
	m.phase = "battle"
	-- статистика матча (Shared.PlayerStats): золото в казну и лагеря по игрокам, башни по сторонам.
	-- По UserId, а не по объекту Player: кто вышел и вернулся в тот же матч, не теряет сделанного (отчёт dot 225)
	m.statGold, m.statCamps, m.statTowers = {}, {}, { 0, 0 }
	m.startedAt = os.clock()
	m.races = {}
	for side = 1, 2 do
		local p = m.players[side]
		local race = p and p:GetAttribute("Race")
		m.races[side] = Races.isValid(race) and race or (p and Races.Default or Races.random())
		-- парадный облик бойцов игрока (только вид: флажок цвета стороны на спине)
		Visuals.sideParade[side] = p ~= nil and p:GetAttribute("CosParade") == true
	end
	m.messages = battleMessages(m)
	m.advice = {} -- [игрок] = { instead, n, text }: личный совет вместо общей строки instead (её номер в m.news — n)
	for side = 1, 2 do
		-- коротко: на телефоне сообщение боя занимает две строки по 50 букв. Золото уходит в казну само
		m.messages[side] = "Враг: " .. Races.get(m.races[3 - side]).name .. ". Бейте зверей в лагерях, с золотом возвращайтесь на базу."
	end
	m.armies = { Army.newState(m.slots[1]), Army.newState(m.slots[2]) } -- цены уровней растут с числом героев стороны (Config.Army.teamPrice)
	m.waveIndex = 0
	m.onSpawn = onSpawn
	m.onKill = function(e)
		if e.kind ~= "building" and e.part then
			local x, z = Sim.viewPoint(e)
			Heroes.soulFrom(Vector3.new(x, 0, z), e.side) -- душа солдата — Повелителю мёртвых рядом
		end
		onKill(e)
		-- снесённая башня приносит золото в казну того, кто её снёс
		if e.kind == "building" and (e.btype == "Tower" or e.btype == "GateTower") and m.armies then
			local taker = 3 - e.side
			if m.statTowers then
				m.statTowers[taker] += 1 -- статистика: башен снесено стороной
			end
			if (Config.Army.towerIncome or 0) > 0 then
				Army.deposit(m.armies[taker], income(m, taker, Config.Army.towerIncome))
			end
			-- цель на линии: герой стороны получает опыт и золото в карман (в казну его надо донести)
			local xp = Config.Army.towerXp or 0
			local gold = Config.Army.towerPocket or 0
			-- награда каждому герою стороны: людям и ботам-напарникам
			for _, p in ipairs(teamOf(m, taker)) do
				if p.Parent then
					if xp > 0 then
						Heroes.addXp(p, xp)
					end
					if gold > 0 then
						Heroes.addPocket(p, gold)
					end
					-- куда идти, говорит полоса советов: она может звать в лагерь по пути (отчёт dot 494)
					Heroes.notify(p, string.format("Армия снесла башню: +%d опыта, +%d золота в карман", xp, gold))
				end
			end
			BotHero.addXp(taker, xp)
			BotHero.addPocket(taker, gold)
			-- защитник узнаёт, где потерял башню (отчёт dot 248). Число в строке обязательно: одинаковый текст
			-- подряд клиент второй раз не показывает
			local left = 0
			for _, t in ipairs(m.towers[e.side][e.lane]) do
				if t.hp > 0 then
					left += 1
				end
			end
			if left > 0 then -- пала последняя: вместо этого скажем про ворота (m.onGateOpen)
				m.messages[e.side] = string.format("%s: ваша башня пала, осталось %d.", Config.LaneNames[Config.lanePlace(e.lane, e.side)], left)
			end
			if not e.isGateTower and Sim.hornOpen(m, e.side) then -- пала последняя внешняя башня: это бывает раз за матч
				m.messages[e.side] = "Внешние башни пали. Открылся Рог: он усилит все три линии."
				m.messages[taker] = "Внешние башни врага пали. У него открылся Рог последнего рубежа."
			end
			m.dirty = true
		end
	end
	m.onShot = onShot
	m.onHit = onHit
	m.onLastStand = onLastStand
	m.onGateOpen = function(side, lane)
		onGateOpen(side, lane)
		m.gatesFell = m.gatesFell or { {}, {} }
		table.insert(m.gatesFell[side], lane) -- скажет gateNews перед отправкой состояния
		m.dirty = true
	end
	-- карта ещё строится (в Studio до 17 с, отчёт dot 330): ждём, только пока в матче кто-то есть.
	-- Игроку это говорит метка ArenaWait (плашка в DraftUI)
	while not worldReady do
		if worldError then
			error("мир не построен: " .. worldError)
		end
		if m.aborted then
			return
		end
		task.wait(0.2)
	end
	m.startedAt = os.clock() -- стройка карты в длительность матча не входит
	-- Кто остался гулять у замков после прошлого матча, уходит на площадку лобби:
	-- при смене расы замок перестраивается, и пол под ним на миг исчезает.
	local lobbySpawn = workspace:FindFirstChild("LobbySpawn")
	for _, p in ipairs(Players:GetPlayers()) do
		local character = p.Character
		local rootPart = character and character.PrimaryPart
		if lobbySpawn and rootPart and not teamSide(m, p)
			and math.abs(math.abs(rootPart.Position.X) - Config.Map.CitadelX) < Config.Map.CastleRadius + 20 then
			task.spawn(Heroes.teleport, p, lobbySpawn.CFrame + Vector3.new(0, 4, 0))
		end
	end
	-- Заставка для новичков: история двух королей на своей карте (замки Королевства и Детей Полуночи), её можно
	-- пропустить. Идёт до постройки матча. Упала — матч идёт без неё.
	local storyShown = false
	-- Учебный матч полную не ждёт: новичок увидит её перед первым настоящим.
	if m.botDifficulty ~= "tutorial" and MatchIntro.wantsStory(everyone(m)) then
		storyShown = true
		local storyFrom = os.clock()
		local storyOk, storyErr = pcall(function()
			Visuals.setRaces(MatchIntro.RACES[1], MatchIntro.RACES[2])
			resetArena()
			MatchIntro.story(everyone(m), function(p)
				return teamSide(m, p)
			end, arena, function()
				return m.aborted
			end)
		end)
		if not storyOk then
			warn("Заставка матча: " .. tostring(storyErr))
			MatchIntro.clear()
		end
		m.startedAt += os.clock() - storyFrom -- заставка не портит «самую быструю победу»
	end
	if m.aborted then
		return -- все вышли за время истории: строить не для кого (отчёт dot 344)
	end
	local racesFrom = os.clock()
	Visuals.setRaces(m.races[1], m.races[2]) -- замки перестраиваются, только если раса сменилась
	m.startedAt += os.clock() - racesFrom
	if m.aborted then
		return
	end
	resetArena()
	local cardsOk, cardsErr = pcall(Visuals.buildCardModels) -- без них карточки прокачки показывают иконки
	if not cardsOk then
		warn("Модели для карточек: " .. tostring(cardsErr))
	end
	fxQueue = {}
	Ground.forget()
	m.buildingHpMult = Config.Army.buildingHpMult
	Sim.buildBases(m)
	Sim.startWar(m)
	m.built = true
	LaneDefense.setup(m, arena, {
		Config = Config,
		Sim = Sim,
		Geo = Geo,
		fx = fx,
		notify = function(player, text)
			Heroes.notify(player, text)
		end,
		match = function()
			return currentMatch == m and m or nil
		end,
	})
	Heroes.resetGold(matchHeroes(m))
	for side = 1, 2 do
		fillBots(m, side)
	end

	local lastTurn = Army.lastTurn()
	for turn = 1, lastTurn do
		if m.aborted or m.winner then
			break
		end
		m.turn = turn
		workspace:SetAttribute("BattleTurn", turn) -- алтари, возрождение героев, кэмпы
		if turn == 1 then
			for _, p in ipairs(everyone(m)) do
				Heroes.sendToAltar(p)
			end
			-- знамёна игроков у алтарей: алтари ставятся на первом ходу (BattleTurn)
			pcall(Cosmetics.matchBanners, m.players)
			-- Короткая заставка: чья Цитадель чья. Кто только что видел полную, идёт сразу к выбору класса.
			if not storyShown then
				local introFrom = os.clock()
				local introOk, introErr = pcall(MatchIntro.play, everyone(m), function(p)
					return teamSide(m, p)
				end, m.races, function(e)
					return Visuals.buildUnit(e, partCFrame(e), arena)
				end, function()
					return m.aborted
				end)
				if not introOk then
					warn("Заставка матча: " .. tostring(introErr))
					MatchIntro.clear()
				end
				m.startedAt += os.clock() - introFrom -- заставка не портит «самую быструю победу»
			end
			-- Выбор класса и первой способности до первой волны (отчёт dot 65): не дольше classPickTime,
			-- раньше, если все выбрали. В учебном матче класс не спрашиваем.
			-- Список героев каждый раз свежий: опоздавший, вошедший посреди выбора, выбирает вместе со всеми (отчёт dot 353)
			if m.botDifficulty ~= "tutorial" then
				Heroes.openClassPick(matchHeroes(m))
				m.heroPick = "open"
			end
			setArenaWait(m, nil) -- после ClassOpen: сначала окно класса, способность за ним. И для вошедших во время заставки
			if m.botDifficulty ~= "tutorial" then
				local until_ = workspace:GetServerTimeNow() + Config.HeroClasses.pickTime
				workspace:SetAttribute("ClassPickUntil", until_)
				local deadline = os.clock() + Config.HeroClasses.pickTime
				while os.clock() < deadline and not m.aborted and Heroes.classPickPending(matchHeroes(m)) do
					task.wait(0.25)
				end
				workspace:SetAttribute("ClassPickUntil", nil)
			end
			-- в учебном матче первую способность выбирают по подсказке урока, сами
			Heroes.closeClassPick(matchHeroes(m), m.botDifficulty ~= "tutorial")
			m.heroPick = m.heroPick and "done"
		end
		for side = 1, 2 do
			Sim.refillMilitia(m, side)
		end
		m.phase = "battle"
		workspace:SetAttribute("GatesLocked", nil) -- ход начался: ворота снова открываются перед своими
		m.wavesInTurn = Army.wavesIn(turn)
		for w = 1, m.wavesInTurn do
			if m.aborted or m.winner then
				break
			end
			m.waveInTurn = w
			m.deadline = os.clock() + Config.Army.waveEvery
			spawnWaves(m)
			if w == 1 and turn > 1 and m.botDifficulty ~= "tutorial" then
				adviseBehind(m)
			end
			if w == 1 and Sim.berserk(turn) then -- после совета отстающим: это важнее. Число нужно и клиенту: одинаковый текст он не повторяет
				setMessage(m, (string.gsub(string.format("Берсерк! Обе армии сильнее: по бойцам ×%g, по зданиям ×%g.",
					Sim.berserk(turn), Sim.berserk(turn, true)), "(%d)%.(%d)", "%1,%2")))
			end
			sendState(m)
			runFor(m, Config.Army.waveEvery)
		end
		if m.aborted or m.winner or turn == lastTurn then
			break
		end
		-- Передышка: новые волны не выходят, бой на линиях доигрывается
		m.phase = "pause"
		m.waveInTurn = nil
		m.deadline = os.clock() + Config.Army.pause
		workspace:SetAttribute("BattleTurn", turn + 1) -- в передышку мёртвые герои возрождаются сразу
		-- Правило ilias: в начале каждого хода все герои переносятся на свою базу, а в передышку ворота
		-- закрыты и с базы не выйти. Золото в кармане сохраняется, из-за пушки герой встаёт сам.
		workspace:SetAttribute("GatesLocked", true)
		-- все люди команды (в «2 на 2» их двое) и все боты стороны
		for side = 1, 2 do
			for _, p in ipairs(teamOf(m, side)) do
				Heroes.sendToAltar(p)
			end
			BotHero.sendHome(side)
		end
		setMessage(m, "Передышка перед ходом " .. (turn + 1) .. ". Золото само уходит в казну, выберите новых бойцов.")
		sendState(m)
		runFor(m, Config.Army.pause)
	end

	workspace:SetAttribute("GatesLocked", nil)
	workspace:SetAttribute("MatchOver", true) -- итог решён: лавка закрыта и в окне празднования (отчёт dot 85)
	if not m.aborted then
		Sim.decideWinner(m)
		-- Итог в профиль пишем сразу, как определён победитель, до празднования: кто выйдет в эти
		-- секунды, получит свой итог, а не «вышел», и соперник не останется без записи
		-- (и печати: награда за матч начисляется ровно один раз по номеру матча, MatchRewards)
		m.rewards = m.rewards or {} -- [игрок] = карточка наград, которую ему ещё не показали
		for _, p in ipairs(everyone(m)) do
			m.rewards[p] = recordResult(m, p)
		end
		m.resultRecorded = true
		-- матч решён: выжившие победители празднуют, проигравшие сникают, и только потом поле пустеет
		if m.winner and m.winner ~= 0 then
			fx({ k = "cheer", side = m.winner })
			flushFx()
			task.wait(Config.VictoryPause or 3.5)
		end
		Sim.endBattle(m) -- выжившие уходят с поля
		m.phase = "ended"
		m.deadline = nil
		for side = 1, 2 do
			m.messages[side] = resultText(m, side)
		end
		sendState(m)
		-- карточка наград: после празднования, когда поле опустело (вышедшим в эти секунды печати уже записаны)
		for p, out in pairs(m.rewards) do
			if not out.deferred then
				task.spawn(Profiles.sendReward, p, out) -- ждёт записи профиля
			end
		end
		m.rewards = {}
	end
	LaneDefense.clear()
	Heroes.resetGold(matchHeroes(m))
end

------------------------------------------------------------------
-- Лобби: очередь на арену
------------------------------------------------------------------
-- Игрок выбирает режим (Shared.Modes: 1 против бота, 1 на 1, 2 на 2, 2 против 2 ботов) и встаёт в очередь.
-- В опубликованной игре лобби собирает из очереди готовую группу и переносит её в отдельную комнату
-- (свой резервный сервер, Server.Rooms), так что матчей сразу идёт сколько угодно.
-- В Studio переносов нет, поэтому там (и для учебного боя) матч идёт на арене этого же сервера, по одному.
local queue = {} -- { player = Player, mode = id из Shared.Modes или "tutorial", difficulty = сложность бота, here = играть тут }
local moving = {} -- [player] = режим: игрок уже переносится в комнату матча
local startNext -- объявлено ниже
local joinLate -- опоздавший в комнате матча встаёт на место бота (объявлено ниже)
-- Комната матча (ROOM): кого ждём и когда всех вернут в лобби
-- offer — кому предложено «Ещё раз» после матча с ботом, again — кто его нажал (новый матч вот-вот начнётся)
local room = { cfg = nil, started = false, firstAt = nil, backAt = nil, offer = nil, again = nil }

local function sideOf(m, player)
	return teamSide(m, player)
end

-- Группы друзей лобби (Shared.Parties). Запись очереди группы: q.player — лидер, q.members — все.
local parties = Parties.new()

-- Люди записи очереди
local function membersOf(q)
	return q.members or { q.player }
end

local function queueIndex(player)
	for i, q in ipairs(queue) do
		if q.player == player or (q.members and table.find(q.members, player)) then
			return i
		end
	end
	return nil
end

-- Снять заявку. Она была из сборки, что ждала арену здесь: оставшимся ищем пару заново в общей очереди
local function dropEntry(i)
	local q = table.remove(queue, i)
	if q and q.here then
		task.defer(startNext)
	end
end

local function removeFromQueue(player)
	local i = queueIndex(player)
	if i then
		dropEntry(i)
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
		local list = {}
		for _, p in ipairs(teamOf(m, side)) do
			table.insert(list, p.DisplayName)
		end
		for _ = #list + 1, (m.slots and m.slots[side] or 1) do
			table.insert(list, "бот")
		end
		names[side] = table.concat(list, " и ")
	end
	return string.format("%s против %s, ход %d", names[1], names[2], m.turn or 1)
end

------------------------------------------------------------------
-- Группы друзей: что видит каждый игрок в лобби
------------------------------------------------------------------
-- Кому сначала предлагать Лёгкого: новичку и тому, кто раз за разом проигрывает Среднему
local function wantsEasy(p)
	return byProfile(p, function(data)
		return PlayerStats.wantsEasy(data, Config.Bot)
	end)
end

local function partyWantsEasy(party)
	for _, member in ipairs(party.members) do
		if wantsEasy(member) then
			return true
		end
	end
	return false
end

local function partyInfo(p)
	local party = Parties.partyOf(parties, p)
	if not party then
		return nil
	end
	local list, green = {}, partyWantsEasy(party)
	if party.leader == p then
		party.greenSent = green -- что лидер видел в последний раз (greenChanged)
	end
	for _, member in ipairs(party.members) do
		table.insert(list, {
			name = member.DisplayName,
			userId = member.UserId,
			leader = member == party.leader,
			ready = member == party.leader or party.ready[member] == true,
			me = member == p,
		})
	end
	-- стороны группы: в «1 на 1» двое друзей — соперники, в «2 на 2» первые двое синие (Modes.splitGroups)
	local def = party.mode and Modes.get(party.mode)
	local sides = nil
	if def and not def.vsBots and #party.members > def.perSide then
		sides = { {}, {} }
		for side, list in ipairs(Parties.sides(party, def.perSide)) do
			for _, member in ipairs(list) do
				table.insert(sides[side], member.DisplayName)
			end
		end
	end
	return {
		members = list,
		isLeader = party.leader == p,
		mode = party.mode,
		difficulty = party.difficulty,
		green = green, -- в группе есть новичок: лидеру сначала предлагаем Лёгкого бота (отчёт dot 461)
		allReady = Parties.allReady(party),
		sides = sides,
		max = Parties.MAX,
	}
end

local function invitesInfo(p)
	local list = {}
	for _, from in ipairs(Parties.invitesFor(parties, p, os.clock())) do
		if from.Parent == Players then
			table.insert(list, { player = from, name = from.DisplayName, userId = from.UserId })
		end
	end
	return list
end

-- Другие игроки сервера для списка «Игроки» (не больше 30)
local function peopleInfo(p)
	local list = {}
	local mine = Parties.partyOf(parties, p)
	for _, other in ipairs(Players:GetPlayers()) do
		if other ~= p and #list < 30 then
			local theirs = Parties.partyOf(parties, other)
			local busy = moving[other] ~= nil or (currentMatch ~= nil and sideOf(currentMatch, other) ~= nil)
			table.insert(list, {
				player = other,
				name = other.DisplayName,
				userId = other.UserId,
				together = mine ~= nil and theirs == mine,
				inParty = theirs ~= nil and theirs ~= mine,
				busy = busy,
			})
		end
	end
	return list
end

-- Сколько людей в комнате из тех, кого ждём
local function roomInfo(player)
	local cfg = room.cfg
	local need, here = 0, 0
	if cfg then
		for side = 1, 2 do
			for _, id in ipairs(cfg.sides[side]) do
				need += 1
				if Players:GetPlayerByUserId(id) then
					here += 1
				end
			end
		end
	end
	return {
		mode = cfg and cfg.mode or nil,
		need = need,
		here = here,
		started = room.started,
		backIn = room.backAt and not room.again and math.max(0, math.ceil(room.backAt - os.clock())) or nil,
		againBot = room.offer == player and room.offerBot or nil, -- с каким ботом будет «Ещё раз»
		canAgain = room.offer == player, -- кнопку видит только тот, чьё нажатие примем
		again = room.again ~= nil,
	}
end

-- Вывески зон старта в замке-лобби (Visuals/LobbyCastle): название режима и сколько людей ждут
local zoneSigns = nil
local lastZoneText = {}
local function updateZoneSigns(waiting)
	if ROOM then
		return
	end
	if not zoneSigns then
		local castle = workspace:FindFirstChild("LobbyCastle")
		local folder = castle and castle:FindFirstChild("Zones")
		if not folder then
			return
		end
		zoneSigns = {}
		for _, d in ipairs(folder:GetChildren()) do
			local label = d.Name == "ZoneSign" and d:FindFirstChild("ZoneLabel")
			if label then
				table.insert(zoneSigns, { mode = d:GetAttribute("Mode"), title = label:FindFirstChild("Title"), sub = label:FindFirstChild("Waiting") })
			end
		end
	end
	for _, sign in ipairs(zoneSigns) do
		local mode = Modes.get(sign.mode)
		if mode and sign.title and sign.sub then
			local n = waiting[sign.mode] or 0
			local line = (mode.humans > 1 and n > 0) and string.format("ждут: %d из %d", n, mode.humans) or "встаньте в круг"
			if lastZoneText[sign] ~= line then
				lastZoneText[sign] = line
				sign.title.Text = mode.name
				sign.sub.Text = line
			end
		end
	end
end

-- Каждому игроку уходит его статус: в матче, в очереди, переносится в комнату или свободен
local function sendLobby(only)
	local waiting = {}
	for _, q in ipairs(queue) do
		waiting[q.mode] = (waiting[q.mode] or 0) + #membersOf(q) -- людей, а не заявок: группа друзей — двое
	end
	updateZoneSigns(waiting)
	local arena = arenaLine()
	for _, p in ipairs(only and { only } or Players:GetPlayers()) do
		local status, mode, position, lessonPlace = "idle", nil, nil, nil
		if currentMatch and sideOf(currentMatch, p) then
			status = "playing"
		elseif moving[p] then
			status, mode = "moving", moving[p]
		else
			local i = queueIndex(p)
			if i then
				status, mode, position = "queued", queue[i].mode, i
				if mode == "tutorial" and currentMatch then
					-- учебные бои идут по одному на арене лобби: место среди тех, кто ждёт эту же арену
					lessonPlace = 0
					for k = 1, i do
						if queue[k].mode == "tutorial" or queue[k].here or not Rooms.canTeleport() then
							lessonPlace += 1
						end
					end
				end
			end
		end
		LobbyEvent:FireClient(p, {
			status = status,
			mode = mode,
			position = position,
			lessonPlace = lessonPlace,
			queueSize = #queue,
			waiting = waiting,
			waitingPvp = waiting.duel or 0,
			arena = not Rooms.canTeleport() and arena or nil, -- с комнатами арена лобби занята только учебным боем
			online = #Players:GetPlayers(),
			room = ROOM and roomInfo(p) or nil,
			party = not ROOM and partyInfo(p) or nil,
			invites = not ROOM and invitesInfo(p) or nil,
			people = not ROOM and peopleInfo(p) or nil,
		})
	end
end

-- Обёртка: что бы ни случилось внутри матча, арена освобождается, а игроки узнают об этом
local matchCounter = 0
-- teams = { {люди синей стороны}, {люди красной} }, slots = { героев на синей, на красной } (по умолчанию по 1)
local function runMatch(teams, botDifficulty, slots)
	local m = Sim.newMatch()
	m.botDifficulty = botDifficulty or Config.Bot.default
	matchCounter += 1
	m.id = matchCounter -- клиент возвращает его с каждым действием: действие из прошлого матча не заденет новый
	currentMatch = m
	m.teams = { table.clone(teams[1] or {}), table.clone(teams[2] or {}) }
	m.slots = { math.max(1, slots and slots[1] or 1), math.max(1, slots and slots[2] or 1) }
	syncCaptains(m)
	-- на каких сторонах начинали люди: там бот — только заместитель (метки в шапке)
	m.humanSides = { #m.teams[1] > 0, #m.teams[2] > 0 }
	local all = everyone(m)
	m.arenaWait = true
	m.profileMode = (#teamOf(m, 1) > 0 and #teamOf(m, 2) > 0) and "pvp" or "bot"
	-- Герои (Server.Heroes) по этим меткам знают, чей алтарь и сколько ждать возрождения
	for _, p in ipairs(all) do
		local side = teamSide(m, p)
		p:SetAttribute("Lesson", m.botDifficulty == "tutorial" or nil) -- до MatchSide: по ней SkillsUI не открывает окно сразу
		p:SetAttribute("MatchId", m.id) -- остаётся и после матча: по ней клиент узнаёт карточку наград своего последнего боя
		p:SetAttribute("ArenaWait", m.arenaWait) -- тоже до MatchSide: до боя его окон нет
		p:SetAttribute("MatchSide", side)
		-- место на стороне: напарник встаёт рядом, а не в том же месте. В комнате матча место каждого — из
		-- описания: место недошедшего остаётся за ним (там пока бот), отчёт dot 108
		p:SetAttribute("MatchSlot", room.cfg and Modes.slotOf(room.cfg, p.UserId) or table.find(m.teams[side], p))
	end
	-- сколько героев на стороне: в 2 на 2 кэмпы крепче (Server/Heroes/Creeps, Config.Creeps.scale)
	workspace:SetAttribute("SideHeroes1", m.slots[1])
	workspace:SetAttribute("SideHeroes2", m.slots[2])
	sendLobby()
	local ok, err = xpcall(playMatch, debug.traceback, m)
	-- первым делом: матч упал в фазе выбора — следующий бой не заблокирован, даже если ниже что-то упадёт (отчёт dot 88, 95)
	workspace:SetAttribute("ClassPickUntil", nil)
	pcall(MatchIntro.clear)
	if not ok then
		-- обычный конец матча сбрасывает героев сам, а упавший до этого не дошёл: предметы, зелья и уровень
		-- уходили в лобби и на Арену (отчёт dot 390). Вышедших раньше не трогаем: они уже сброшены и могут быть в бою на Арене
		pcall(Heroes.resetGold, matchHeroes(m))
	end
	workspace:SetAttribute("SideHeroes1", nil)
	workspace:SetAttribute("SideHeroes2", nil)
	-- пушки и якоря снимаем при любом конце матча, даже если playMatch упал (отчёт тестера 25)
	pcall(LaneDefense.clear)
	pcall(Cosmetics.clearMatch)
	Visuals.sideParade = { false, false }
	local botOk, botErr = pcall(BotHero.stop, m) -- упавший стоп ботов не оставляет ход и ворота висеть (отчёт dot 98)
	if not botOk then
		warn("Уборка ботов после матча: " .. tostring(botErr))
	end
	workspace:SetAttribute("BattleTurn", nil)
	workspace:SetAttribute("GatesLocked", nil)
	workspace:SetAttribute("MatchOver", nil) -- и при аварийном конце матча ворота не остаются закрытыми (отчёт dot 64)
	-- опоздавшие, вставшие вместо бота (joinLate), тоже снимаются с матча (отчёт dot 71)
	for _, p in ipairs(everyone(m)) do
		if not table.find(all, p) then
			table.insert(all, p)
		end
	end
	for _, p in ipairs(all) do
		if p.Parent then
			p:SetAttribute("MatchSide", nil)
			p:SetAttribute("ArenaWait", nil)
			p:SetAttribute("MatchSlot", nil)
			p:SetAttribute("HornOpen", nil)
			p:SetAttribute("CD_Horn", nil)
		end
		local party = Parties.partyOf(parties, p)
		if party then
			Parties.resetReady(party) -- следующий бой группы снова по «Готов»
		end
	end
	if not ok then
		warn("Матч прерван из-за ошибки: " .. tostring(err))
		m.aborted = true
		for _, player in ipairs(everyone(m)) do
			StateEvent:FireClient(player, { phase = "ended", trouble = true, message = worldError and WORLD_FAILED or "Матч прерван из-за ошибки на сервере. Начните новый." })
		end
	end
	-- после учебного или местного боя герои уходят с арены обратно во двор замка-лобби
	-- (в комнате матча тоже: там их ждёт возврат в лобби). Через несколько секунд, чтобы увидеть итог.
	local spawnAt = workspace:FindFirstChild("LobbySpawn")
	if spawnAt then
		local back = table.clone(all)
		task.delay(m.aborted and 0 or 6, function()
			for _, p in ipairs(back) do
				-- тот же вопрос задаём и после подгрузки мира у героя (отчёт dot 80): пока грузилось,
				-- игрок мог уйти в новый матч, на свою базу или в Арена
				local function stillInLobby()
					return p.Parent == Players and not (currentMatch and sideOf(currentMatch, p))
						and p:GetAttribute("MatchSide") == nil and p:GetAttribute("InHomeBase") == nil
						and p:GetAttribute("InTrials") == nil
				end
				if stillInLobby() then
					task.spawn(Heroes.teleport, p, spawnAt.CFrame + Vector3.new(0, 4, 0), stillInLobby)
				end
			end
		end)
	end
	if m.aborted then
		clearArena() -- матч не доигран: убираем постройки и юнитов, чтобы не висели до следующего
	end
	if currentMatch == m then
		currentMatch = nil
	end
	sendLobby()
	task.defer(startNext) -- арена свободна: запускаем следующих из очереди
	return m
end

-- Забрать из очереди записи с номерами idx (по возрастанию): игроки по порядку очереди
-- Возвращает всех людей по порядку очереди и их записи списками (группы друзей держатся вместе)
local function takeFromQueue(idx)
	local group, groups = {}, {}
	for k = #idx, 1, -1 do
		local members = membersOf(queue[idx[k]])
		table.insert(groups, 1, members)
		for j = #members, 1, -1 do
			table.insert(group, 1, members[j])
		end
		table.remove(queue, idx[k])
	end
	return group, groups
end

-- Номера игроков по записям: для описания матча (друзья — на одной стороне)
local function idsOf(groups)
	local out = {}
	for i, members in ipairs(groups) do
		out[i] = {}
		for _, p in ipairs(members) do
			table.insert(out[i], p.UserId)
		end
	end
	return out
end

-- Перенос группы в отдельную комнату матча. Если Roblox откажет, группа играет здесь, на арене лобби.
-- attempts — сколько раз эта сборка уже не смогла открыть комнату (после двух отказов играем на арене лобби)
local movingAttempt = {} -- [player] = номер попытки переноса: старый таймер не снимет новую попытку
local roomOfAttempt = {} -- [номер попытки] = { code = код комнаты, cfg = описание, retried = {[player]=true} }
local attemptCounter = 0
-- Сколько ждём, что принятый перенос увезёт игрока. Отпустим рано — медленный перенос ещё жив, а игрок уже
-- получит второй билет в другую комнату (отчёт dot 212)
local MOVE_WAIT = 60
Heroes.classLocked = function(player)
	return moving[player] ~= nil -- раса и класс уже записаны в описание матча
end
local function sendGroup(modeId, group, difficulty, groups, fails)
	groups = groups or { group }
	attemptCounter += 1
	local attempt = attemptCounter
	for _, p in ipairs(group) do
		moving[p] = modeId
		movingAttempt[p] = attempt
	end
	sendLobby()
	local races, classes = {}, {}
	for _, p in ipairs(group) do
		races[p.UserId] = p:GetAttribute("Race")
		classes[p.UserId] = p:GetAttribute("HeroClass")
	end
	local cfg = Modes.makeConfig(modeId, idsOf(groups), difficulty, races, true, classes)
	cfg.attempt = attempt -- по нему поздний отказ переноса узнаёт свою попытку (Rooms.onTeleportFailed)
	-- группы друзей: после матча их вернут в лобби вместе и соберут снова
	cfg.parties = {}
	for _, ids in ipairs(idsOf(groups)) do
		if #ids >= 2 then
			table.insert(cfg.parties, ids)
		end
	end
	-- Новый сервер должен прочитать уже записанный профиль. Запись не прошла и со второй попытки — не
	-- переносим (отчёт dot 98): матч идёт на арене этого сервера, профиль остаётся здесь, ничего не теряется.
	local saved = Profiles.saveBeforeMove(group) or Profiles.saveBeforeMove(group)
	local ok, err, code
	if saved then
		ok, err, code = Rooms.sendToMatch(group, cfg)
	else
		ok, err = false, "профиль не записан перед переносом"
		fails = math.max(fails or 0, 1) -- ниже станет 2: играем здесь
	end
	if ok then
		-- код комнаты: если у кого-то перенос сорвётся уже после ответа Roblox, он догонит группу
		roomOfAttempt[attempt] = code and { code = code, cfg = cfg, retried = {} } or nil
		task.delay(120, function()
			roomOfAttempt[attempt] = nil
		end)
		-- Roblox принял перенос. Если у кого-то он всё же сорвётся (Rooms.onTeleportFailed), игрок
		-- вернётся в лобби; а если игрок просто завис, через MOVE_WAIT снимаем отметку сами.
		task.delay(MOVE_WAIT, function()
			for _, p in ipairs(group) do
				if moving[p] and movingAttempt[p] == attempt and p.Parent == Players then
					moving[p] = nil
					movingAttempt[p] = nil
					StateEvent:FireClient(p, { notice = "Не удалось войти в матч. Выберите режим ещё раз." })
				end
			end
			sendLobby()
		end)
		return
	end
	-- Комната не открылась. Записи возвращаются в начало общей очереди (их место раньше всех новых),
	-- а если кто-то за это время вышел, оставшиеся просто ждут замену в той же очереди.
	-- После второго отказа подряд сборка играет на арене этого сервера.
	fails = (fails or 0) + 1
	-- на арену этого сервера идёт только сборка целиком: если кто-то вышел, остаток ждёт
	-- замену в общей очереди (иначе он подбирал бы себе пару только среди «играющих тут»)
	local whole = true
	for _, g in ipairs(groups) do
		for _, p in ipairs(g) do
			if p.Parent ~= Players then
				whole = false
			end
		end
	end
	if not whole then
		fails = 0
	end
	local here = fails >= 2 and { size = #group } or nil
	warn(string.format("Комната матча не открылась (попытка %d): %s", fails, tostring(err)))
	for k = #groups, 1, -1 do
		local members = {}
		for _, p in ipairs(groups[k]) do
			if movingAttempt[p] == attempt then
				moving[p] = nil
				movingAttempt[p] = nil
			end
			if p.Parent == Players then
				table.insert(members, p)
				StateEvent:FireClient(p, { notice = here and "Отдельная комната не открылась. Матч пройдёт на арене этого сервера."
					or "Комната не открылась, пробуем ещё раз…" })
			end
		end
		if #members > 0 then
			table.insert(queue, 1, { player = members[1], members = #members > 1 and members or nil,
				mode = difficulty == "tutorial" and "tutorial" or modeId, -- учебная заявка остаётся учебной (отчёт dot 212)
				difficulty = difficulty, here = here, fails = fails })
		end
	end
	startNext()
end

-- Кого можно запустить на арене этого сервера: всё подряд в Studio, отказ переноса и учебный бой, если арена
-- свободна и он первый на неё. Остальные учебные уходят в свои комнаты: новичок не ждёт чужой матч (отчёт dot 201)
local function playsHere(q)
	if q.here or not Rooms.canTeleport() then
		return true
	elseif q.mode ~= "tutorial" or currentMatch or worldError then -- карты здесь нет: в комнате построится своя
		return false
	end
	for _, other in ipairs(queue) do
		if other.here or other.mode == "tutorial" then
			return other == q
		end
	end
	return false
end
-- Для подбора состава учебный бой — обычный бой с ботом
local function asBot(q)
	return q.mode == "tutorial" and { player = q.player, mode = "bot" } or q
end

-- Сборка, которой Roblox отказал дважды, ждёт арену этого сервера вся вместе (here — общая метка, size —
-- сколько в ней людей). Кто-то ушёл — остальные снова ищут пару в общей очереди: иначе новый соперник
-- и оставшийся стояли бы в разных очередях и не встретились никогда (отчёт dot 218)
local function unpinBroken()
	local people = {}
	for _, q in ipairs(queue) do
		if q.here then
			people[q.here] = (people[q.here] or 0) + #membersOf(q)
		end
	end
	for _, q in ipairs(queue) do
		if q.here and people[q.here] < q.here.size then
			q.here, q.fails = nil, nil
		end
	end
end

-- Сложность бота для собранных записей: у двоих незнакомых она может быть разной — берём ту, что легче,
-- и говорим об этом тому, кто выбрал другую (отчёт dot 218)
local function commonDifficulty(idx)
	local list = {}
	for k, i in ipairs(idx) do
		list[k] = queue[i].difficulty
	end
	local common = Modes.easiest(list, Config.Bot.order)
	for _, i in ipairs(idx) do
		local own = queue[i].difficulty
		if own and own ~= common then
			for _, p in ipairs(membersOf(queue[i])) do
				StateEvent:FireClient(p, { notice = string.format("Напарник выбрал сложность «%s»: играем на ней.", Config.Bot.levels[common].name) })
			end
		end
	end
	return common
end

function startNext()
	-- вышедших из игры в очереди быть не должно, но проверяем
	for i = #queue, 1, -1 do
		for _, p in ipairs(membersOf(queue[i])) do
			if p.Parent ~= Players then
				dropEntry(i)
				break
			end
		end
	end
	unpinBroken()
	if ROOM then
		sendLobby()
		return -- в комнате матча очереди нет: матч один, его запускает startRoom
	end
	-- 1. Готовые группы уходят в свои комнаты сразу, сколько бы их ни было
	if Rooms.canTeleport() then
		while true do
			local view, map = {}, {}
			for i, q in ipairs(queue) do
				if not playsHere(q) then
					table.insert(view, asBot(q))
					table.insert(map, i)
				end
			end
			local modeId, idx = Modes.pickGroup(view)
			if not modeId then
				break
			end
			local real = {}
			for k, v in ipairs(idx) do
				real[k] = map[v]
			end
			local difficulty = commonDifficulty(real)
			local fails = 0
			for _, i in ipairs(real) do
				fails = math.max(fails, queue[i].fails or 0)
			end
			local group, groups = takeFromQueue(real)
			task.spawn(sendGroup, modeId, group, difficulty, groups, fails)
		end
	end
	-- 2. Арена этого сервера: один матч за раз, первым идёт тот, кто раньше встал в очередь
	if currentMatch then
		sendLobby()
		return
	end
	local view, map = {}, {}
	for i, q in ipairs(queue) do
		if playsHere(q) then
			table.insert(view, asBot(q))
			table.insert(map, i)
		end
	end
	local modeId, idx = Modes.pickGroup(view)
	if modeId then
		local real = {}
		for k, v in ipairs(idx) do
			real[k] = map[v]
		end
		local difficulty = commonDifficulty(real)
		local _, groups = takeFromQueue(real)
		local per = Modes.get(modeId).perSide
		task.spawn(runMatch, Modes.splitGroups(modeId, groups), difficulty, { per, per })
		return
	end
	sendLobby()
end

-- Игрок покидает матч (вышел из игры или нажал «Выйти из матча»): за его базу доигрывает бот.
-- Если людей в матче не осталось, матч останавливается и арена освобождается.
local function dropFromMatch(m, player, stillOnline)
	local side = teamSide(m, player)
	if not side then
		return
	end
	local undecided = m.phase ~= "ended" and not m.resultRecorded
	if undecided and m.winner then
		-- Цитадель уже пала, а общая запись итогов ещё не дошла (доли секунды): это итог, а не «вышел» (отчёт dot 158)
		undecided = false
		m.rewards = m.rewards or {}
		m.rewards[player] = recordResult(m, player)
	end
	local decided = m.winner ~= nil and not undecided
	local left = {
		slot = player:GetAttribute("MatchSlot") or 1,
		class = table.find(Config.HeroClasses.order, player:GetAttribute("HeroClass")) and player:GetAttribute("HeroClass") or nil,
		xp = player:GetAttribute("XP") or 0,
		shards = player:GetAttribute("Shards") or 0,
	}
	table.remove(m.teams[side], table.find(m.teams[side], player))
	syncCaptains(m)
	if undecided then
		Profiles.recordMatch(player, "left", m.profileMode) -- вышел до конца: матч в счётчики наград не идёт
	end
	if player.Parent then
		player:SetAttribute("MatchSide", nil)
		player:SetAttribute("ArenaWait", nil)
		player:SetAttribute("MatchSlot", nil)
		player:SetAttribute("HornOpen", nil)
		player:SetAttribute("CD_Horn", nil)
		-- Тот же сброс, что в конце матча: предметы, зелья, уровень и скелеты в лобби и на Арену не уходят (отчёты dot 366, 375).
		-- Опыт и осколки для бота на его месте уже записаны в left; золото на поле остаётся остальным
		Heroes.resetGold({ player }, true)
	end
	if #everyone(m) == 0 then
		m.aborted = true
	elseif m.messages and not decided then -- матч решён, идёт празднование: замена уже ни к чему (проверка dot на 68b84ee)
		if #teamOf(m, side) > 0 then
			m.messages[side] = "Напарник вышел из матча. Его место занял бот."
		else
			m.messages[3 - side] = "Соперник вышел из матча. За его базу доигрывает бот."
		end
		if m.built then -- до постройки боты встанут сами
			fillBots(m, side, Config.Bot.default, left)
		end
		sendState(m)
	end
	if stillOnline and player then
		-- матч уже решён: вышедший видит свой итог и карточку наград, а не только «вы вышли» (отчёт dot 165)
		-- Номер и итог матча нужны звуку победы, а в уроке ещё и предложению идти дальше (отчёт dot 366)
		local result = decided and ((m.winner == 0 and "draw") or (m.winner == side and "win") or "lose") or nil
		StateEvent:FireClient(player, { phase = "ended", message = decided and resultText(m, side) or "Вы вышли из матча.",
			matchId = result and m.id, result = result, lesson = result and m.botDifficulty == "tutorial" or nil })
		local out = decided and m.rewards and m.rewards[player]
		if out then
			m.rewards[player] = nil -- второй раз после празднования не показываем
			if not out.deferred then
				task.spawn(Profiles.sendReward, player, out)
			end
		end
		local character = player.Character
		local spawn = workspace:FindFirstChild("LobbySpawn")
		if character and character.PrimaryPart and spawn then
			task.spawn(Heroes.teleport, player, spawn.CFrame + Vector3.new(0, 4, 0))
		end
	end
	sendLobby()
end

------------------------------------------------------------------
-- Подключения
------------------------------------------------------------------
local function enqueue(player, mode, difficulty)
	if currentMatch and sideOf(currentMatch, player) then
		sendState(currentMatch) -- игрок уже в матче: просто напоминаем ему состояние
		return
	end
	if ROOM or moving[player] then
		sendLobby(player) -- в комнате матча и во время переноса новых заявок нет
		return
	end
	if worldError and not Rooms.canTeleport() then
		StateEvent:FireClient(player, { notice = WORLD_FAILED })
		sendLobby(player)
		return
	end
	-- Группа друзей встаёт в очередь целиком, по кнопке лидера и когда напарник нажал «Готов».
	-- Учебный бой — всегда одиночный.
	local party = mode ~= "tutorial" and Parties.partyOf(parties, player) or nil
	if mode == "tutorial" and Parties.partyOf(parties, player) then
		StateEvent:FireClient(player, { notice = "Учебный бой одиночный: друзья останутся в лобби." })
	end
	local members = nil
	if party then
		if party.leader ~= player then
			StateEvent:FireClient(player, { notice = "Режим выбирает и начинает лидер группы." })
			sendLobby(player)
			return
		end
		if not Parties.allReady(party) then
			StateEvent:FireClient(player, { notice = "Ждём, пока все в группе нажмут «Готов»." })
			sendLobby(player)
			return
		end
		-- «Готов» нажимали на свой режим и сложность: другое, каким бы путём ни пришло, спрашиваем заново (отчёт dot 465)
		local def = Modes.get(mode)
		local function same(id) -- «против бота» группе и есть «2 против 2 ботов»
			return id == "bot" and "teambot" or id
		end
		if same(party.mode) ~= same(mode) or (def and def.vsBots and party.difficulty ~= difficulty) then
			local i = queueIndex(player)
			if i and queue[i].members then
				dropEntry(i)
			end
			Parties.setMode(parties, player, mode, difficulty)
			StateEvent:FireClient(player, { notice = "Режим или сложность сменились: ждём, пока все в группе снова нажмут «Готов»." })
			sendLobby()
			return
		end
		members = Parties.members(party)
		for _, p in ipairs(members) do
			if moving[p] or (currentMatch and sideOf(currentMatch, p)) or p:GetAttribute("InHomeBase") ~= nil or p:GetAttribute("InTrials") ~= nil then
				StateEvent:FireClient(player, { notice = p.DisplayName .. " сейчас занят: в матче, на своей базе или на Арене." })
				sendLobby(player)
				return
			end
		end
		if mode == "bot" then
			mode = "teambot" -- вдвоём против бота — это «2 против 2 ботов»
		end
		-- в режим помещается не больше mode.humans людей: вчетвером — только «2 на 2» между собой
		local def = Modes.get(mode)
		if def and #members > def.humans then
			StateEvent:FireClient(player, { notice = string.format("В «%s» группа до %d человек. Втроём и вчетвером — круг «2 на 2».", def.name, def.humans) })
			sendLobby(player)
			return
		end
	end
	local at = queueIndex(player)
	if at and queue[at].mode == mode and queue[at].player == player then
		queue[at].difficulty = difficulty or queue[at].difficulty -- сложность бота можно сменить, стоя в очереди
		sendLobby(player) -- повтор той же заявки место в очереди не меняет
		return
	end
	for _, p in ipairs(members or { player }) do
		removeFromQueue(p)
	end
	table.insert(queue, { player = player, members = members, mode = mode, difficulty = difficulty })
	startNext()
end


local lastLobbyAt = {}

-- «Отмена» (в том числе выход из круга) считается отдельно: сразу за ней приходит выбор нового круга,
-- и общий лимит глотал бы одно из двух (отчёт dot 108). Заявку она снимает всегда, как бы часто ни шла:
-- иначе вышедшего из круга унесло бы в матч (отчёт dot 296). Лимит только на ответ, когда снимать нечего
local lastCancelAt = {}
local function lobbyTooOften(player, action)
	local now = os.clock()
	if action == "cancel" then
		if now - (lastCancelAt[player] or 0) < 0.3 and not queueIndex(player) then
			return true
		end
		lastCancelAt[player] = now
		return false
	end
	if now - (lastLobbyAt[player] or 0) < 0.3 then
		return true
	end
	lastLobbyAt[player] = now
	return false
end

-- Вернуть игрока из комнаты матча в лобби
local backing = {} -- [player] = номер операции возврата
local backCounter = 0
local sendBack
function sendBack(players, retried)
	-- друзья из одной группы возвращаются вместе: только так они попадут на один сервер лобби
	local groups = room.cfg and room.cfg.parties or {}
	local wanted = {}
	for _, p in ipairs(players) do
		wanted[p] = true
		for _, ids in ipairs(groups) do
			if table.find(ids, p.UserId) then
				for _, id in ipairs(ids) do
					local friend = Players:GetPlayerByUserId(id)
					if friend and not (currentMatch and sideOf(currentMatch, friend)) then
						wanted[friend] = true
					end
				end
			end
		end
	end
	local list = {}
	backCounter += 1
	local op = backCounter
	for p in pairs(wanted) do
		if p.Parent == Players and not backing[p] then
			backing[p] = op
			table.insert(list, p)
		end
	end
	if #list == 0 then
		return
	end
	task.spawn(function()
		-- печати и покупки этого матча записываются до переноса (отчёт dot 105): без подтверждённой записи
		-- не переносим — лобби иначе прочитало бы старый профиль. Повторяем до минуты с паузами;
		-- только если хранилище так и не ответило, переносим, а копию допишет выход игрока.
		local saved = false
		for attempt = 1, 6 do
			if Profiles.saveBeforeMove(list) then
				saved = true
				break
			end
			if attempt == 2 then
				for _, p in ipairs(list) do
					if p.Parent == Players then
						StateEvent:FireClient(p, { notice = "Сохранение задерживается. Награды пока не подтверждены, подождите." })
					end
				end
			end
			task.wait(5)
		end
		if not saved then
			warn("Перенос в лобби до подтверждённой записи профиля: допишем после выхода")
		end
		local classes = {}
		for _, p in ipairs(list) do
			classes[tostring(p.UserId)] = p:GetAttribute("HeroClass")
		end
		local ok, err = Rooms.backToLobby(list, groups, op, classes)
		if not ok then
			warn("Не удалось вернуть в лобби: " .. tostring(err))
			for _, p in ipairs(list) do
				if backing[p] == op then
					backing[p] = nil
				end
				if p.Parent == Players then
					StateEvent:FireClient(p, { notice = "Не получилось вернуться в лобби. Нажмите «В лобби» ещё раз." })
				end
			end
			return
		end
		-- Roblox принял возврат, но игрок так и не ушёл и отказа не пришло: через 30 с снимаем
		-- отметку этой операции (по её номеру, отчёт dot 97). Если друзья из его группы уже ушли,
		-- сразу отправляем его следом с тем же составом группы: лобби соберёт её, пока ждёт
		-- остальных (до двух минут, tryReform), — группа не распадается (отчёт dot 105)
		task.delay(30, function()
			local stuck = {}
			for _, p in ipairs(list) do
				if backing[p] == op and p.Parent == Players then
					backing[p] = nil
					table.insert(stuck, p)
				end
			end
			if #stuck == 0 then
				return
			end
			if #stuck < #list and not retried then
				for _, p in ipairs(stuck) do
					StateEvent:FireClient(p, { notice = "Возврат в лобби задержался. Пробуем ещё раз." })
				end
				sendBack(stuck, true)
			else
				for _, p in ipairs(stuck) do
					StateEvent:FireClient(p, { notice = "Не получилось вернуться в лобби. Нажмите «В лобби» ещё раз." })
				end
			end
		end)
	end)
end

-- Кому сейчас предложено «Ещё раз» (nil — никому). Метка Rematch у игрока — до какого времени сервера
-- можно нажать: по ней кнопку показывает карточка наград (MatchRewardUI)
-- RematchBot — сложность бота в новом бою: она написана на кнопке
local function setOffer(player, bot)
	if room.offer == player then
		if player and room.offerBot ~= bot then -- кнопка уже на экране: меняется только соперник, отсчёт прежний
			room.offerBot = bot
			player:SetAttribute("RematchBot", bot)
		end
		return
	end
	if room.offer then
		room.offer:SetAttribute("Rematch", nil)
		room.offer:SetAttribute("RematchBot", nil)
	end
	room.offer, room.offerBot = player, player and bot or nil
	if player then
		player:SetAttribute("RematchBot", bot)
		player:SetAttribute("Rematch", workspace:GetServerTimeNow() + room.backAt - os.clock())
	end
end

-- Действия группы, которые меняют её состав, режим или готовность (отчёт dot 106: раньше ветки
-- проверяли перенос по-разному)
local PARTY_ACTIONS = { invite = true, accept = true, leaveParty = true, ready = true, partyMode = true, partyRotate = true, start = true }

-- Кто-то из группы игрока (или сам игрок) уже переносится в комнату матча: состав зафиксирован билетом
local function partyMoving(player)
	if moving[player] then
		return true
	end
	local party = Parties.partyOf(parties, player)
	for _, member in ipairs(party and party.members or {}) do
		if moving[member] then
			return true
		end
	end
	return false
end

LobbyEvent.OnServerEvent:Connect(function(player, action, arg, extra)
	if lobbyTooOften(player, action) then
		return
	end
	if PARTY_ACTIONS[action] then
		-- «Готов» — только true или false: другое значение не считаем снятием готовности
		if action == "ready" and type(arg) ~= "boolean" then
			return
		end
		local busy = partyMoving(player)
		if action == "accept" and typeof(arg) == "Instance" and arg:IsA("Player") then
			busy = busy or partyMoving(arg)
		end
		if busy then
			StateEvent:FireClient(player, { notice = "Бой уже найден, группа переносится. Изменить группу можно после боя." })
			sendLobby(player)
			return
		end
	end
	if action == "mode" then
		-- выбор режима на экране лобби: arg — режим из Shared.Modes, extra — сложность бота
		if not Modes.isPlayable(arg) then
			StateEvent:FireClient(player, { notice = "Этот режим скоро появится." })
			sendLobby(player)
			return
		end
		local difficulty = nil
		if Modes.get(arg).vsBots then
			difficulty = (Config.Bot.levels[extra] and extra ~= "tutorial") and extra or Config.Bot.default
		end
		enqueue(player, arg, difficulty)
	elseif action == "bot" then
		-- старая кнопка и учебный бой: второй аргумент — сложность бота (учебный бой идёт на арене лобби)
		if arg == "tutorial" and Config.Bot.levels.tutorial then
			enqueue(player, "tutorial", "tutorial")
		else
			enqueue(player, "bot", Config.Bot.levels[arg] and arg or Config.Bot.default)
		end
	elseif action == "pvp" then
		enqueue(player, "duel")
	elseif action == "cancel" then
		removeFromQueue(player)
		sendLobby()
	elseif action == "leave" then
		local m = currentMatch
		local side = m and sideOf(m, player)
		if side and arg == m.id then -- выход из прошлого матча не должен задеть новый
			local decided = m.winner ~= nil
			dropFromMatch(m, player, true)
			if ROOM then
				-- матч решён: даём прочитать итог и награды; второе нажатие «В лобби» увозит сразу
				task.delay(decided and 5 or 0, sendBack, { player })
			end
		elseif ROOM and not side then
			sendBack({ player }) -- в комнате, но не в матче (опоздал или матч кончился): в лобби
		end
	elseif action == "toLobby" then
		if ROOM and not (currentMatch and sideOf(currentMatch, player)) then
			sendBack({ player })
		end
	elseif action == "again" then
		-- «Ещё раз» после матча с ботом: предложение одно, второе нажатие уже ничего не найдёт
		if room.offer == player and not backing[player] then
			setOffer(nil)
			room.again = player
			sendLobby()
		end
	elseif action == "hello" then
		sendLobby(player)
	elseif ROOM then
		return -- в комнате матча групп нет: их собирают в лобби
	elseif action == "invite" then
		-- позвать игрока этого сервера в свою группу
		if typeof(arg) ~= "Instance" or not arg:IsA("Player") or arg.Parent ~= Players then
			return
		end
		local ok, why = Parties.invite(parties, player, arg, os.clock())
		StateEvent:FireClient(player, { notice = ok and ("Приглашение отправлено: " .. arg.DisplayName .. ".") or why })
		sendLobby(arg)
		sendLobby(player)
	elseif action == "accept" or action == "decline" then
		if typeof(arg) ~= "Instance" or not arg:IsA("Player") then
			return
		end
		if action == "decline" then
			-- сообщаем позвавшему, только если его приглашение ещё живо (отчёт dot 106)
			local live = table.find(Parties.invitesFor(parties, player, os.clock()), arg) ~= nil
			Parties.decline(parties, player, arg)
			if live and arg.Parent == Players then
				StateEvent:FireClient(arg, { notice = player.DisplayName .. " отказался от приглашения." })
			end
			sendLobby(player)
			return
		end
		local party, why = Parties.accept(parties, player, arg, os.clock())
		if party then
			-- состав группы поменялся: прежний поиск (билет на старый состав) снимается у всех
			local hadTicket = false
			for _, member in ipairs(party.members) do
				if queueIndex(member) then
					hadTicket = true
				end
				removeFromQueue(member)
			end
			if hadTicket and party.leader.Parent == Players then
				StateEvent:FireClient(party.leader, { notice = player.DisplayName .. " вошёл в группу. Поиск остановлен: начните заново." })
			end
		else
			StateEvent:FireClient(player, { notice = why })
		end
		sendLobby()
	elseif action == "leaveParty" then
		local party = Parties.partyOf(parties, player)
		if party then
			for _, member in ipairs(party.members) do
				if moving[member] then
					-- состав группы уже ушёл в комнату матча вместе с переносом: выйти можно после боя (отчёт dot 91)
					StateEvent:FireClient(player, { notice = "Бой уже найден, группа переносится. Выйти из группы можно после боя." })
					sendLobby()
					return
				end
			end
			for _, p in ipairs(party.members) do
				removeFromQueue(p) -- группа распалась: её поиск снимается
			end
			Parties.leave(parties, player)
		end
		sendLobby()
	elseif action == "ready" then
		local party = Parties.partyOf(parties, player)
		if arg ~= true and party then
			for _, member in ipairs(party.members) do
				if moving[member] then
					-- бой уже найден, группа переносится: отменить нельзя, говорим об этом (отчёт dot 80)
					StateEvent:FireClient(player, { notice = "Бой уже найден, группа переносится. Отменить сейчас нельзя." })
					sendLobby()
					return
				end
			end
		end
		Parties.setReady(parties, player, arg == true)
		if arg ~= true then
			-- напарник передумал: поиск группы снимается, пока он снова не нажмёт «Готов»
			local party = Parties.partyOf(parties, player)
			local i = party and queueIndex(party.leader)
			if i and queue[i].members then
				dropEntry(i)
				StateEvent:FireClient(party.leader, { notice = player.DisplayName .. " снял «Готов». Поиск остановлен." })
			end
		end
		sendLobby()
	elseif action == "partyMode" then
		-- лидер выбирает режим группы; начинает кнопкой «Начать» (action "start")
		if Modes.isPlayable(arg) then
			local difficulty = nil
			if Modes.get(arg).vsBots or arg == "bot" then
				difficulty = (Config.Bot.levels[extra] and extra ~= "tutorial") and extra or Config.Bot.default
			end
			local party = Parties.partyOf(parties, player)
			local i = party and party.leader == player and queueIndex(player)
			if i and queue[i].members and (party.mode ~= arg or party.difficulty ~= difficulty) then
				dropEntry(i) -- режим сменили во время поиска: старый поиск снимается
			end
			Parties.setMode(parties, player, arg, difficulty)
		end
		sendLobby()
	elseif action == "partyRotate" then
		-- лидер меняет расстановку сторон группы (вчетвером или втроём в «2 на 2»)
		local party = Parties.partyOf(parties, player)
		local i = party and party.leader == player and queueIndex(player)
		if i and queue[i].members then
			dropEntry(i) -- стороны поменялись: прежний поиск снимается
		end
		Parties.rotate(parties, player)
		sendLobby()
	elseif action == "start" then
		local party = Parties.partyOf(parties, player)
		if party and party.leader == player and party.mode then
			-- сложность бота лидер мог поменять после выбора режима: берём ту, что пришла с «Начать»
			if party.difficulty and Config.Bot.levels[arg] and arg ~= "tutorial" and arg ~= party.difficulty then
				-- напарник соглашался на другую сложность: спрашиваем его снова, а старый поиск снимаем (отчёт dot 80)
				local i = queueIndex(player)
				if i and queue[i].members then
					dropEntry(i)
				end
				Parties.setMode(parties, player, party.mode, arg)
				StateEvent:FireClient(player, { notice = "Сложность сменилась: ждём, пока все в группе снова нажмут «Готов»." })
				sendLobby()
				return
			end
			enqueue(player, party.mode, party.difficulty)
		end
	end
end)

-- Расу можно сменить только между матчами: во время матча база и армия уже построены
local lastRaceAt = {}
ChooseRaceEvent.OnServerEvent:Connect(function(player, race)
	if not Races.isValid(race) then
		return
	end
	if player:GetAttribute("Race") == race then
		return -- та же раса: ничего не меняется
	end
	local now = os.clock()
	if now - (lastRaceAt[player] or 0) < 0.1 then
		return
	end
	lastRaceAt[player] = now
	if currentMatch and teamSide(currentMatch, player) then
		return
	end
	if moving[player] or ROOM then
		return -- раса уже уехала с описанием матча (Modes.makeConfig): во время переноса не меняется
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

-- Выбор варианта нового уровня армии. В 1х1 выбирает сам игрок, в 2х2 оба голосуют.
local lastChoiceAt = {}
ArmyChoiceEvent.OnServerEvent:Connect(function(player, index, matchId, level)
	local m = currentMatch
	if not m or not m.armies or matchId ~= m.id or m.winner or workspace:GetAttribute("MatchOver") then
		return -- матч решён: выбор уже ничего не меняет (отчёт dot 366)
	end
	local side = sideOf(m, player)
	if not side then
		return
	end
	local now = os.clock()
	if now - (lastChoiceAt[player] or 0) < 0.2 then
		return
	end
	lastChoiceAt[player] = now
	-- голос привязан к уровню, за который голосовали: запоздалый клик не уйдёт в следующий выбор
	if type(level) ~= "number" then
		return
	end
	if Army.vote(m.armies[side], player, index, level, os.clock()) then
		m.votes = m.votes or {}
		m.votes[player.UserId] = (m.votes[player.UserId] or 0) + 1
		m.dirty = true
	end
end)

-- Золото из кармана героя пришло в казну его стороны
-- Солдаты для меча и способностей героя: найти рядом, прочитать, ранить
Heroes.setSoldiers({
	near = function(side, pos, radius)
		local m = currentMatch
		local list = {}
		if m and m.units and m.phase ~= "ended" then
			for _, u in ipairs(Sim.unitsNear(m, side, pos.X, pos.Z, radius, true)) do
				if u.model and u.part then
					table.insert(list, u.model)
				end
			end
		end
		return list
	end,
	get = function(model)
		local e = unitByModel[model]
		if e and e.hp > 0 and e.part then
			-- позиция бойца в бою, а не его серверной модели: модель двигает клиент, на сервере она стоит у ворот
			-- (отчёт dot 26: меч и умения проверяли дальность и стену до места спавна). Именно там, где его видит игрок:
			-- в проёме ворот гигант нарисован по центру, и удар по видимому обязан попасть (отчёт dot 337)
			local x, z = Sim.viewPoint(e)
			local pos = Vector3.new(x, Ground.y(x, z) + 2, z)
			local look = Vector3.new(e.fx or 1, 0, e.fz or 0)
			if look.Magnitude < 0.01 then
				look = Vector3.xAxis
			end
			return { root = { Position = pos, CFrame = CFrame.lookAt(pos, pos + look) },
				hum = { Health = e.hp, MaxHealth = e.maxHp }, soldier = e }
		end
		return nil
	end,
	damage = function(model, amount, player, dir, push)
		local m = currentMatch
		local e = unitByModel[model]
		if not m or not e or e.hp <= 0 or m.phase == "ended" then
			return 0
		end
		-- Бьёт только участник этого матча и только чужих солдат (зритель из лобби без стороны не в счёт)
		local side = typeof(player) == "Instance" and player:GetAttribute("MatchSide")
		if not side or teamSide(m, player) ~= side or e.side == side then
			return 0
		end
		local dealt = Sim.hurt(m, e, amount)
		if push == "each" then -- волна во все стороны («Арумагус»): каждого толкает своим направлением
			if dir and e.hp > 0 then
				Sim.pushUnit(m, e, dir.X, dir.Z, LDC.push.dist)
			end
			return dealt
		end
		-- один взмах толкает группу один раз, даже если задел нескольких (было: три толчка, 12 стадов вместо 4)
		m.lastPush = m.lastPush or {}
		if push and dir and os.clock() - (m.lastPush[player] or -1) > 0.2 then
			m.lastPush[player] = os.clock()
			local x, z = Sim.viewPoint(e)
			Sim.pushUnits(m, e.side, x, z, LDC.push.radius, dir.X, dir.Z, LDC.push.dist)
		end
		return dealt
	end,
})

-- С 4 хода смерть героя роняет знамя: армия этой стороны 10 с бьёт слабее
Heroes.onHeroDied = function(player)
	local m = currentMatch
	if not m or not m.players or m.phase ~= "battle" or (m.turn or 1) < LDC.banner.fromTurn then
		return
	end
	do
		local side = teamSide(m, player)
		if side then
			Sim.weaken(m, side, LDC.banner.duration, LDC.banner.mult)
			m.messages[side] = string.format("Герой пал, знамя упало: армия %d с бьёт на %d%% слабее.",
				LDC.banner.duration, math.floor((1 - LDC.banner.mult) * 100 + 0.5))
			m.messages[3 - side] = "Вражеский герой пал: его армия ненадолго ослабла."
			m.dirty = true
		end
	end
end

-- Рог последнего рубежа: это приказ армии, поэтому трубить можно и за пушкой, и пока герой ждёт возрождения
local lastHornAt = {}
HornEvent.OnServerEvent:Connect(function(player)
	local now = os.clock()
	if now - (lastHornAt[player] or 0) < 0.2 then
		return
	end
	lastHornAt[player] = now
	local m = currentMatch
	local side = m and m.built and teamSide(m, player)
	if side and blowHorn(m, side, player:GetAttribute("MatchSlot")) then
		sendState(m) -- перезарядка на кнопке сразу, а не со следующей рассылкой
	end
end)

Heroes.onTeleport = function(player)
	LaneDefense.leave(player)
end
local lastLeaveAt = {}
LeaveCannonEvent.OnServerEvent:Connect(function(player)
	local now = os.clock()
	if now - (lastLeaveAt[player] or 0) < 0.2 then
		return -- выход идемпотентный, но поток запросов не нужен
	end
	lastLeaveAt[player] = now
	LaneDefense.leave(player)
end)

-- Лагерь зачищен: каждому игроку матча, получившему долю награды, +1 в статистику
Heroes.onCampCleared = function(players)
	local m = currentMatch
	if not (m and m.statCamps) or m.phase == "ended" then
		return
	end
	for _, p in ipairs(players) do
		if teamSide(m, p) then
			m.statCamps[p.UserId] = (m.statCamps[p.UserId] or 0) + 1
		end
	end
end

-- Золота в кармане и казне впервые хватило на уровень армии: говорим один раз, пора нести (совет dot 240)
Heroes.onPocket = function(player, amount)
	local m = currentMatch
	local side = m and m.armies and teamSide(m, player)
	if not side or m.phase == "ended" or m.botDifficulty == "tutorial" then
		return
	end
	local st = m.armies[side]
	local price = Army.nextPrice(st)
	local sum = st.treasury + Heroes.pocket(player)
	if price and not st.choice and sum >= price and sum - amount < price and not player:GetAttribute("AtBase") then
		Heroes.notify(player, string.format("Хватает на %d уровень армии: возвращайтесь на базу", st.level + 1))
	end
end

Heroes.onDeposit = function(player, side, amount)
	local m = currentMatch
	if m and m.armies and teamSide(m, player) == side and m.phase ~= "ended" then
		local st = m.armies[side]
		if m.statGold then
			m.statGold[player.UserId] = (m.statGold[player.UserId] or 0) + amount -- статистика: сдано в казну этим игроком
		end
		local before = Army.forestLeft(st, m.turn or 1)
		Army.forestDeposit(st, amount, m.turn or 1, player)
		if before > 0 and Army.forestLeft(st, m.turn or 1) <= 0 and Config.Army.forest then
			Heroes.notify(player, string.format("Лес в этом ходу дал %d золота: дальше до конца хода в казну идёт %d%%",
				Config.Army.forest.cap, math.floor((Config.Army.forest.over or 0) * 100 + 0.5)))
		end
		m.dirty = true
	end
end

-- Игрок вышел из игры: убираем его из очереди, а в матче за его базу доигрывает бот
Players.PlayerRemoving:Connect(function(player)
	lastChoiceAt[player] = nil
	lastLobbyAt[player] = nil
	lastCancelAt[player] = nil
	lastRaceAt[player] = nil
	lastLeaveAt[player] = nil
	lastHornAt[player] = nil
	moving[player] = nil
	movingAttempt[player] = nil
	backing[player] = nil
	local party = Parties.partyOf(parties, player)
	if party then
		for _, p in ipairs(party.members) do
			removeFromQueue(p) -- напарник ушёл из игры: поиск группы снимается
		end
	end
	Parties.remove(parties, player)
	removeFromQueue(player)
	local m = currentMatch
	local side = m and sideOf(m, player)
	if side then
		dropFromMatch(m, player, false)
	else
		sendLobby()
	end
end)

Players.PlayerAdded:Connect(function()
	task.delay(2, sendLobby)
end)

-- Профиль друга догрузился или изменился, и совет «сначала Лёгкий» для группы стал другим: сразу сообщаем
-- группе (отчёт dot 474). «Готов» здесь не трогаем: он снимется, только если сменится сложность.
if not ROOM then
	local function greenChanged(player)
		local party = Parties.partyOf(parties, player)
		if party and party.greenSent ~= partyWantsEasy(party) then
			for _, member in ipairs(party.members) do
				sendLobby(member)
			end
		end
	end
	Profiles.onLoaded(greenChanged) -- первая загрузка
	Profiles.onChanged(greenChanged)
	local function watchLesson(player) -- пока профиля нет, судим по уроку
		player:GetAttributeChangedSignal("TutorialDone"):Connect(function()
			greenChanged(player)
		end)
	end
	Players.PlayerAdded:Connect(watchLesson)
	for _, p in ipairs(Players:GetPlayers()) do
		watchLesson(p)
	end
end

-- Друзья вернулись из комнаты матча: собираем их группу заново, когда оба на сервере.
-- Группа собирается, только если каждый из её людей пришёл с одним и тем же составом.
local pendingParty = {} -- [userId] = { ids = {...}, at = os.clock(), key = комната и состав }
local REFORM_WAIT = 45 -- столько ждём остальных: застрявшего комната отправляет следом через 30 с
-- Собрать группу из тех, кто вернулся с составом key. partial — не все дошли: хватит и двоих
local function reform(ids, key, partial)
	local list = Parties.gather(pendingParty, ids, key, os.clock(), function(id)
		local p = Players:GetPlayerByUserId(id)
		return p and not Parties.partyOf(parties, p) and not moving[p] and p or nil
	end, partial)
	if list and Parties.form(parties, list) then
		for _, p in ipairs(list) do
			pendingParty[p.UserId] = nil
			removeFromQueue(p) -- состав поменялся: одиночный поиск снимается
		end
		sendLobby()
	end
end
local function tryReform(player)
	local groups, roomId = Rooms.readBackParties(player)
	if not groups then
		return
	end
	for _, ids in ipairs(groups) do
		if table.find(ids, player.UserId) then
			pendingParty[player.UserId] = { ids = ids, at = os.clock(), key = roomId .. ":" .. table.concat(ids, ",") }
			local key = pendingParty[player.UserId].key
			reform(ids, key)
			-- кто-то так и не доехал до матча или вышел: через REFORM_WAIT собираем вернувшихся (отчёт dot 108)
			if pendingParty[player.UserId] and #ids > 2 then
				task.delay(REFORM_WAIT, reform, ids, key, true)
			end
			return
		end
	end
end
if not ROOM then
	Players.PlayerRemoving:Connect(function(player)
		pendingParty[player.UserId] = nil -- вышел: зайдёт обычным путём — старая группа не соберётся
	end)
	Players.PlayerAdded:Connect(tryReform)
	Players.PlayerAdded:Connect(function(player)
		Heroes.setClass(player, Rooms.readBackClass(player)) -- класс из матча остаётся и в лобби
	end)
end

-- Перенос сорвался у игрока: он остался в лобби и снова может выбрать режим
-- Отказ сверяется с номером своей операции: поздний отказ старой попытки или отказ без номера
-- не снимает текущие отметки (отчёты dot 72, 83)
Rooms.onTeleportFailed(function(player, result, message, attempt, kind)
	warn(string.format("Перенос не удался у %s: %s %s", player.Name, result, message))
	if kind == "back" then
		if attempt and backing[player] == attempt then
			backing[player] = nil
			StateEvent:FireClient(player, { notice = "Не получилось вернуться в лобби. Нажмите «В лобби» ещё раз." })
		end
		return
	end
	if kind ~= "match" or not attempt or movingAttempt[player] ~= attempt then
		return
	end
	if string.find(result, "IsTeleporting", 1, true) then
		return -- прежний перенос ещё идёт и увезёт игрока сам: нового не начинаем, отметку снимет таймер
	end
	-- группа уже в комнате, а у этого игрока перенос сорвался: один раз догоняем её по коду комнаты,
	-- там он встанет на своё место вместо бота-заместителя
	local info = roomOfAttempt[attempt]
	if info and not info.retried[player] and player.Parent == Players then
		info.retried[player] = true
		-- у повтора свой номер: отказ исходного переноса и отказ повтора не путаются, а если
		-- отметку сняли (новый выбор режима, выход), уже запланированный повтор не уходит (отчёт dot 91)
		attemptCounter += 1
		local retry = attemptCounter
		movingAttempt[player] = retry
		roomOfAttempt[retry] = info -- тот же retried: второго повтора не будет
		task.delay(30, function()
			roomOfAttempt[retry] = nil
			if movingAttempt[player] == retry and player.Parent == Players then
				-- повтор так и не довёз: игрок снова свободен в лобби
				moving[player] = nil
				movingAttempt[player] = nil
				StateEvent:FireClient(player, { notice = "Не удалось войти в матч. Выберите режим ещё раз." })
				sendLobby()
			end
		end)
		local cfg = table.clone(info.cfg)
		cfg.attempt = retry
		StateEvent:FireClient(player, { notice = "Не удалось войти в матч. Пробуем ещё раз." })
		task.spawn(function()
			local ok = Rooms.joinRoom(player, info.code, cfg, function()
				return player.Parent == Players and movingAttempt[player] == retry
			end)
			if not ok and movingAttempt[player] == retry then
				moving[player] = nil
				movingAttempt[player] = nil
				StateEvent:FireClient(player, { notice = "Не удалось войти в матч. Выберите режим ещё раз." })
				sendLobby()
			end
		end)
		return
	end
	moving[player] = nil
	movingAttempt[player] = nil
	StateEvent:FireClient(player, { notice = "Не удалось войти в матч. Выберите режим ещё раз." })
	sendLobby()
end)

------------------------------------------------------------------
-- Комната матча: ждём всех из описания, играем один матч, возвращаем всех в лобби
------------------------------------------------------------------
-- Опоздавший из описания матча занимает место бота-заместителя своей стороны
joinLate = function(m, player, side)
	local per = m.slots and m.slots[side] or 1
	-- после того как итог записан, в матч уже не входят (отчёт dot 83)
	if m.aborted or m.resultRecorded or m.phase == "ended" or #teamOf(m, side) >= per then
		return false
	end
	-- место: то, где стоит бот-заместитель, а если его нет — любое, не занятое человеком.
	-- Не «длина списка»: у вышедшего первого и оставшегося второго иначе было бы два вторых места.
	local taken = {}
	for _, p in ipairs(teamOf(m, side)) do
		local s = p:GetAttribute("MatchSlot")
		if s then
			taken[s] = true
		end
	end
	-- сначала своё место из описания матча
	local own = room.cfg and Modes.slotOf(room.cfg, player.UserId)
	local slot = own and own <= per and not taken[own] and own or nil
	for s = 1, slot and 0 or per do
		if BotHero.has(side, s) and not taken[s] then
			slot = s
			break
		end
	end
	if not slot then
		for s = 1, per do
			if not taken[s] then
				slot = s
				break
			end
		end
	end
	if not slot then
		return false
	end
	BotHero.remove(side, slot)
	table.insert(m.teams[side], player)
	syncCaptains(m)
	player:SetAttribute("MatchId", m.id)
	player:SetAttribute("ArenaWait", m.arenaWait) -- земли у алтаря может ещё не быть: ждёт и встаёт на поле вместе со всеми
	player:SetAttribute("MatchSide", side)
	player:SetAttribute("MatchSlot", slot)
	Heroes.resetGold({ player }, true)
	if m.built then
		Heroes.sendToAltar(player)
	end
	-- Опоздал к выбору героя: успел в него — выбирает со всеми, нет — класс из лобби, а на способность свои 10 секунд
	-- и тот же автоматический выбор. Раньше окно без срока висело посреди боя (отчёт dot 353)
	if m.heroPick == "open" then
		Heroes.openClassPick({ player })
	elseif m.heroPick == "done" then
		task.spawn(function()
			local waitUntil = os.clock() + 15
			while player:GetAttribute("Teleporting") and os.clock() < waitUntil do
				task.wait(0.25) -- мир ещё грузится: срок пойдёт, когда герой встанет на поле
			end
			if player.Parent == Players and player:GetAttribute("MatchId") == m.id and m.phase ~= "ended" then
				Heroes.closeClassPick({ player }, true)
			end
		end)
	end
	if m.messages then
		m.messages[side] = player.DisplayName .. " дошёл до матча и сменил бота."
	end
	sendState(m)
	sendLobby()
	return true
end

local function startRoom()
	local cfg = room.cfg
	local sides = { {}, {} }
	for side = 1, 2 do
		for _, id in ipairs(cfg.sides[side]) do
			local p = Players:GetPlayerByUserId(id)
			if p and not backing[p] then
				table.insert(sides[side], p)
			end
		end
	end
	local mode = Modes.get(cfg.mode)
	-- Бой против людей, а вся сторона соперника не дошла: не подменяем людей ботами молча,
	-- а возвращаем дошедших в лобби с объяснением (они снова встанут в поиск)
	if mode and not mode.vsBots and (#sides[1] == 0 or #sides[2] == 0) then
		room.started = true
		room.backAt = os.clock() + 4
		for _, p in ipairs(Players:GetPlayers()) do
			StateEvent:FireClient(p, { phase = "ended", message = "Соперник не дошёл до комнаты матча. Возвращаем в лобби, матч не засчитан." })
		end
		sendLobby()
		task.wait(4)
		sendBack(Players:GetPlayers())
		return true
	end
	if #sides[1] == 0 then
		return false
	end
	local per = mode and mode.perSide or 1
	room.started = true
	-- не все люди дошли: честно предупреждаем, что пока за них играет бот (опоздавший его сменит)
	if mode and not mode.vsBots then
		for side = 1, 2 do
			if #sides[side] < per then
				for _, p in ipairs(Players:GetPlayers()) do
					StateEvent:FireClient(p, { notice = "Не все игроки дошли до боя. Пока вместо них играет бот: когда игрок придёт, он займёт своё место." })
				end
				break
			end
		end
	end
	local difficulty = cfg.difficulty
	while true do
		local m = runMatch(sides, difficulty, { per, per })
		room.backAt = os.clock() + Modes.BACK_TO_LOBBY_AFTER
		-- «Ещё раз» (решение ilias): только одиночный бой с ботом, не учебный, доигранный до конца.
		-- Кто вышел из матча раньше, в составе уже не значится.
		local solo = cfg.mode == "bot" and cfg.difficulty ~= "tutorial" and not m.aborted and teamOf(m, 1)[1] or nil
		-- раз за разом проигрывает Среднему: «Ещё раз» ведёт к Лёгкому, как и лобби (отчёт dot 467). Сами не поднимаем:
		-- Среднего игрок выберет в лобби. Прогресс может догрузиться, когда кнопка уже на экране (отчёт dot 477)
		local function easeOff()
			if solo and difficulty == "normal" and not Profiles.isBusy(solo) and PlayerStats.normalTooHard(Profiles.get(solo), Config.Bot) then
				difficulty = "easy"
			end
		end
		local function canStay()
			return solo ~= nil and solo.Parent == Players and not backing[solo]
		end
		local sentAt = nil
		while os.clock() < room.backAt and not room.again do
			easeOff()
			setOffer(canStay() and solo or nil, difficulty) -- нажал «В лобби» или вышел: предложение снято
			if not sentAt or os.clock() - sentAt >= 1 then
				sentAt = os.clock()
				sendLobby()
			end
			task.wait(0.25)
		end
		setOffer(nil)
		local again = room.again ~= nil and canStay()
		room.again = nil
		if not again then
			break
		end
		-- новый бой в этой же комнате: тот же замок и класс, сложность — как написано на кнопке; прошлый отсчёт возврата снят
		room.backAt = nil
		sides = { { solo }, {} }
	end
	sendLobby()
	sendBack(Players:GetPlayers())
	return true
end

if ROOM then
	local function arrived(player)
		local cfg = Rooms.readConfig(player, Config.Bot.levels, Races.isValid, Heroes.isClass)
		if cfg and not room.cfg then
			room.cfg = cfg
		end
		-- раса, выбранная в лобби, приезжает вместе с игроком
		local race = room.cfg and room.cfg.races[player.UserId]
		if race then
			player:SetAttribute("Race", race)
		end
		-- и класс героя: ставим до боя, пока герой не у алтаря (отчёт dot 108)
		Heroes.setClass(player, room.cfg and room.cfg.classes[player.UserId])
		room.firstAt = room.firstAt or os.clock()
		local side = room.cfg and Modes.sideOf(room.cfg, player.UserId)
		local m = currentMatch
		if side and room.started and not room.backAt and m and m.phase ~= "ended" and not teamSide(m, player) then
			-- опоздал к началу: встаёт на своё место вместо бота-заместителя
			task.spawn(function()
				local character = player.Character or player.CharacterAdded:Wait()
				if character and currentMatch == m and m.phase ~= "ended" and not teamSide(m, player) then
					if not joinLate(m, player, side) then
						StateEvent:FireClient(player, { notice = m.aborted and "Матч уже закончился: все вышли. Возвращаем в лобби." or "Свободного места в матче нет. Возвращаем в лобби." })
						task.delay(3, sendBack, { player })
					end
				end
			end)
		elseif not side or room.backAt then
			-- чужой или опоздавший после конца матча: в лобби
			task.delay(3, sendBack, { player })
		end
		sendLobby()
	end
	Players.PlayerAdded:Connect(arrived)
	for _, p in ipairs(Players:GetPlayers()) do
		task.spawn(arrived, p)
	end
	task.spawn(function()
		while not room.started do
			task.wait(0.5)
			local cfg = room.cfg
			if cfg then
				local present = {}
				for _, p in ipairs(Players:GetPlayers()) do
					present[p.UserId] = backing[p] == nil or nil -- уже уезжает обратно: не ждём и не считаем
				end
				local timeUp = os.clock() - room.firstAt >= Modes.ARRIVE_TIMEOUT
				if Modes.allArrived(cfg, present) or timeUp then
					-- мир строится несколько секунд: runMatch сам дождётся его
					-- никого из ждавших нет (вышли до начала): матч не запускается, а ждать продолжаем —
					-- напарник мог задержаться и приехать, пока сервер ещё не закрылся
					startRoom()
				end
			end
		end
	end)
end
