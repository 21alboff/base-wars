-- ModuleScript "BotHero" -> ServerScriptService.Server
-- Герой бота-соперника в мире. Решения принимает Shared/BotBrain, здесь — то, что видит игрок:
-- фигура героя бегает по своему лесу, рубит существ в кэмпах, несёт золото в казну,
-- садится за пушку (она стреляет так же, как у игрока) и укрепляет башни.
-- Существа бота не трогают: бой с кэмпом длится столько, сколько посчитал мозг по уровню героя
-- и сложности, а здоровье существ тает в такт этому времени. Награду бот считает сам.
--
-- BotHero.start(m, side, difficulty, deps, slot) — бот занимает место slot (1 или 2) на стороне side
--   (в режимах «2 на 2» и «2 против 2 ботов» на стороне два героя: два бота делят кэмпы, не бьют один и тот же)
-- BotHero.tick(m, dt)                      — шаг из цикла матча
-- BotHero.pick(m, side, level, theirs)      — какой вариант уровня армии берёт бот (nil, если на стороне нет бота)
-- BotHero.stop(m)                          — конец матча
--
-- deps = { Config, Sim, Army, Geo, LaneDefense, Creeps, horn(side, slot) -> true, если протрубил, changed() }

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local HeroLevels = require(Shared:WaitForChild("HeroLevels"))
local Brain = require(Shared:WaitForChild("BotBrain")).new(Config, HeroLevels)
local Ground = require(script.Parent:WaitForChild("Ground")) -- настоящая высота земли
local BotSkills = require(Shared:WaitForChild("BotSkills")).new(Config, HeroLevels)
local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")

local BotHero = {}

local deps = nil
local bots = {} -- ["сторона:место"] = { side, slot, brain, model, root, ... }

local function keyOf(side, slot)
	return side .. ":" .. (slot or 1)
end

-- Боты стороны side по порядку мест
local function botsOf(side)
	local list = {}
	for _, b in pairs(bots) do
		if b.side == side then
			table.insert(list, b)
		end
	end
	table.sort(list, function(a, b)
		return a.slot < b.slot
	end)
	return list
end
local heartbeat = nil

local HIP = 3 -- от земли до середины HumanoidRootPart, если фигуру не удалось измерить
local CLASS_NAMES = { mage = "Маг", rogue = "Лиходей", necro = "Повелитель мёртвых" }
local ANIMS = { walk = "rbxassetid://507777826" }

-- Где корень фигуры, когда она стоит в точке карты. Расчётная высота ниже настоящей земли на 2: бот стоял в ней по пояс
local function stand(model, x, z)
	return Vector3.new(x, Ground.y(x, z) + (model and model:GetAttribute("Hip") or HIP), z)
end

-- От подошвы до середины корня: у R15 это около 3,2, у запасной фигуры из блоков 1,5
local function hipOf(model, root)
	local low = math.huge
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") and (p.Name == "LeftFoot" or p.Name == "RightFoot" or p.Name == "Torso") then
			low = math.min(low, p.Position.Y - p.Size.Y / 2)
		end
	end
	local hip = root.Position.Y - low
	return hip > 1 and hip < 5 and hip or HIP
end

------------------------------------------------------------------
-- Фигура героя
------------------------------------------------------------------
local function buildModel(side, brain)
	local model
	local ok = pcall(function()
		local desc = Instance.new("HumanoidDescription")
		model = Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	end)
	if not ok or not model then
		-- запасной вариант: простая фигура из блоков
		model = Instance.new("Model")
		local root = Instance.new("Part")
		root.Name = "HumanoidRootPart"
		root.Size = Vector3.new(2, 2, 1)
		root.Transparency = 1
		root.Parent = model
		local body = Instance.new("Part")
		body.Name = "Torso"
		body.Size = Vector3.new(2, 3, 1)
		body.Parent = model
		local weld = Instance.new("WeldConstraint")
		weld.Part0, weld.Part1 = root, body
		weld.Parent = body
		Instance.new("Humanoid").Parent = model
		model.PrimaryPart = root
	end
	model.Name = "BotHero" .. side
	local root = model:FindFirstChild("HumanoidRootPart")
	model.PrimaryPart = root
	local color = side == 1 and Color3.fromRGB(70, 120, 230) or Color3.fromRGB(220, 70, 60)
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") then
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.Anchored = false
			if p.Name:find("Torso") or p.Name:find("Arm") then
				p.Color = color
			end
		end
	end
	root.Anchored = true
	model:SetAttribute("Hip", hipOf(model, root))
	local hum = model:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		hum.BreakJointsOnDeath = false
	end
	-- в правой руке меч, у мага посох со светящимся навершием (как у героя игрока)
	local hand = model:FindFirstChild("RightHand") or model:FindFirstChild("Torso")
	local cls = Config.HeroClasses[brain.class]
	if hand and cls and cls.weapon and cls.weapon.ranged then
		local c = cls.weapon.gem or cls.color
		local shaft = Instance.new("Part")
		shaft.Name = "Staff"
		shaft.Size = Vector3.new(0.28, 5.6, 0.28)
		shaft.Color = Color3.fromRGB(84, 56, 38)
		shaft.Material = Enum.Material.Wood
		local orb = Instance.new("Part")
		orb.Name = "Orb"
		orb.Shape = Enum.PartType.Ball
		orb.Size = Vector3.new(0.85, 0.85, 0.85)
		orb.Color = Color3.fromRGB(c[1], c[2], c[3])
		orb.Material = Enum.Material.Neon
		shaft.CFrame = hand.CFrame * CFrame.new(0, 1.2, 0)
		orb.CFrame = hand.CFrame * CFrame.new(0, 4.4, 0)
		for _, p in ipairs({ shaft, orb }) do
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.Massless = true
			p.CastShadow = false
			local weld = Instance.new("WeldConstraint")
			weld.Part0, weld.Part1 = hand, p
			weld.Parent = p
			p.Parent = model
		end
	elseif hand then
		local blade = Instance.new("Part")
		blade.Name = "Sword"
		blade.Size = Vector3.new(0.3, 0.3, 4)
		blade.Color = Color3.fromRGB(210, 215, 225)
		blade.Material = Enum.Material.Metal
		blade.CanCollide = false
		blade.CanQuery = false
		blade.Massless = true
		blade.CFrame = hand.CFrame * CFrame.new(0, -0.5, -2)
		local weld = Instance.new("WeldConstraint")
		weld.Part0, weld.Part1 = hand, blade
		weld.Parent = blade
		blade.Parent = model
	end
	-- подпись над головой
	local gui = Instance.new("BillboardGui")
	gui.Name = "Tag"
	gui.Size = UDim2.fromOffset(200, 44)
	gui.StudsOffset = Vector3.new(0, 4, 0)
	gui.MaxDistance = 160
	gui.AlwaysOnTop = true
	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Size = UDim2.new(1, 0, 0.55, 0)
	title.BackgroundTransparency = 1
	title.TextColor3 = color:Lerp(Color3.new(1, 1, 1), 0.5)
	title.TextStrokeTransparency = 0.3
	title.Font = Enum.Font.GothamBold
	title.TextScaled = true
	title.Parent = gui
	local doing = Instance.new("TextLabel")
	doing.Name = "Doing"
	doing.Size = UDim2.new(1, 0, 0.45, 0)
	doing.Position = UDim2.fromScale(0, 0.55)
	doing.BackgroundTransparency = 1
	doing.TextColor3 = Color3.new(1, 1, 1)
	doing.TextStrokeTransparency = 0.4
	doing.Font = Enum.Font.Gotham
	doing.TextScaled = true
	doing.Parent = gui
	gui.Parent = root
	model:SetAttribute("BotHero", true)
	model:SetAttribute("Side", side)
	model:SetAttribute("HeroClass", brain.class) -- по классу WeaponLook рисует боту посох, меч или кинжал
	model:PivotTo(CFrame.new(stand(model, brain.pos.x, brain.pos.z)))
	model.Parent = workspace
	-- анимации: шаг и взмах меча (если сервер их не загрузит, фигура просто скользит)
	local tracks = {}
	local animator = hum and (hum:FindFirstChildOfClass("Animator") or Instance.new("Animator", hum))
	if animator then
		for name, id in pairs(ANIMS) do
			pcall(function()
				local a = Instance.new("Animation")
				a.AnimationId = id
				tracks[name] = animator:LoadAnimation(a)
			end)
		end
	end
	return model, root, title, doing, tracks
end

local function setTag(b)
	local brain = b.brain
	local text = string.format("Бот · %s · %s %d ур.", brain.D.name, CLASS_NAMES[brain.class] or "Герой", brain.level)
	if b.title.Text ~= text then
		b.title.Text = text
	end
	local doing = Brain.doing(brain)
	if b.castText and os.clock() < (b.castUntil or 0) then
		doing = b.castText -- только что применил способность
	end
	if brain.pocket > 0 and not (brain.task and brain.task.kind == "deposit") then
		doing ..= string.format(" · %d зол.", brain.pocket)
	end
	if b.doing.Text ~= doing then
		b.doing.Text = doing
	end
end

local function play(b, name, on)
	local t = b.tracks[name]
	if not t then
		return
	end
	if on and not t.IsPlaying then
		t:Play(0.15)
	elseif not on and t.IsPlaying then
		t:Stop(0.2)
	end
end

------------------------------------------------------------------
-- Способности бота: выбор по классу (BotSkills) и видимые применения у кэмпа.
-- Урон по кэмпу не меняют: скорость зачистки считает мозг (BotBrain), здесь — чтобы игрок видел,
-- что Лиходей бота делает рывок, а Повелитель мёртвых держит зверей и зовёт скелетов.
------------------------------------------------------------------
local function fxPart(size, cf, color, life, shape)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Size = size
	p.CFrame = cf
	p.Transparency = 0.35
	if shape then
		p.Shape = shape
	end
	p.Parent = workspace
	TweenService:Create(p, TweenInfo.new(life), { Transparency = 1 }):Play()
	Debris:AddItem(p, life + 0.1)
	return p
end

local function staffRemote()
	local folder = ReplicatedStorage:FindFirstChild("HeroRemotes")
	return folder and folder:FindFirstChild("StaffBolt")
end

-- Заряд посоха мага-бота: тот же летящий шар, что у игрока (рисуют клиенты)
local function staffBolt(b, to)
	local remote = staffRemote()
	local orb = b.model:FindFirstChild("Orb")
	if remote and orb then
		b.shots = (b.shots or 0) % #Config.Hero.light.mults + 1
		remote:FireAllClients(nil, orb.Position, to, b.shots == #Config.Hero.light.mults, nil, b.model) -- третий заряд крупнее, как у игрока
	end
end

-- Бот применяет способность у кэмпа: вид по слоту и варианту, подпись над головой на 1,5 с
local function castFx(b, slot, sk, at)
	local ground = Vector3.new(at.X, Ground.y(at.X, at.Z) + 0.2, at.Z)
	if sk.count or sk.window then
		-- скелеты: кости встают вокруг кэмпа
		for i = 1, (type(sk.count) == "table" and sk.count[1] or 3) do
			local a = i * 2.1
			fxPart(Vector3.new(1.4, 3, 1.4), CFrame.new(ground + Vector3.new(math.cos(a) * 4, 1.5, math.sin(a) * 4)), Color3.fromRGB(225, 220, 200), 1.6)
		end
	end
	b.castText = sk.name .. "!"
	b.casts = (b.casts or 0) + 1
	b.model:SetAttribute("CastAt", ground) -- куда: зоны и лучи рисует SkillAction, поэтому раньше Cast
	b.model:SetAttribute("Cast", slot .. tostring(b.skills[slot]) .. b.casts) -- движение тела рисует SkillAction
	b.castUntil = os.clock() + 1.5
end

------------------------------------------------------------------
-- Кэмпы
------------------------------------------------------------------
local function realCamp(b, i)
	return deps.Creeps.campsOf(b.side)[i]
end

-- Существа тают в такт таймеру мозга: к концу таймера кэмп как раз падает
local function hitCamp(b, i, dt)
	local camp = realCamp(b, i)
	local task = b.brain.task
	if not camp or not task or not task.left then
		return nil
	end
	local alive = deps.Creeps.aliveIn(camp)
	if #alive == 0 then
		return nil
	end
	local hp = 0
	for _, c in ipairs(alive) do
		hp += c.hum.Health
	end
	local amount = hp / math.max(task.left, dt) * dt
	local target = alive[1]
	if #alive == 1 then
		amount = math.min(amount, target.hum.Health - 1) -- последний падает только по таймеру
	end
	if amount > 0 then
		deps.Creeps.botHit(target.model, amount, b)
	end
	return target.root.Position
end

local function killCamp(b, i)
	local camp = realCamp(b, i)
	if camp then
		for _, c in ipairs(deps.Creeps.aliveIn(camp)) do
			deps.Creeps.botHit(c.model, c.hum.Health + 1, b)
		end
	end
end

------------------------------------------------------------------
-- Запуск
------------------------------------------------------------------
local function lanesView(m, side, b)
	local lanes = Brain.lanes(m, side, deps.Sim, b.brain.world)
	for lane = 1, 3 do
		lanes[lane].fortifyReady = deps.LaneDefense.fortifyReady(m, side, lane)
	end
	return lanes
end

-- hero — { class, xp, shards } вышедшего игрока: бот доигрывает его героем, а не с первого уровня
function BotHero.start(m, side, difficulty, d, slot, hero)
	deps = d
	slot = slot or 1
	local key = keyOf(side, slot)
	BotHero.remove(side, slot)
	local world = Brain.world(deps.Geo, side)
	local b = { side = side, slot = slot }
	b.gunner = {
		bot = true,
		alive = function()
			return bots[key] == b
		end,
		onStand = function()
			-- пушку отняли (пала её башня): задача кончилась. Вторая пушка линии может быть цела, и сам мозг
			-- этого не заметил бы и «сидел» бы дальше без места (отчёт dot 179)
			b.lane = nil
			local t = b.brain and b.brain.task
			if t and t.kind == "cannon" then
				b.brain.task, b.brain.path = nil, nil
			end
		end,
	}
	b.brain = Brain.create({
		side = side,
		difficulty = difficulty,
		sideHeroes = m.slots and m.slots[side] or 1,
		class = hero and hero.class or nil,
		world = world,
		hooks = {
			deposit = function(gold)
				if m.armies then
					-- учебный бот получает в казну только долю сданного (Config.Bot.levels.tutorial.incomeMult)
					local D = Config.Bot.levels[b.brain.difficulty]
					gold = math.floor(gold * (D and D.incomeMult or 1) + 0.5)
					deps.Army.forestDeposit(m.armies[side], gold, m.turn or 1, "bot")
					deps.changed()
				end
			end,
			campCleared = function(i)
				killCamp(b, i)
			end,
			-- золото боту за кэмп, который он добивает: кэмп мог бить и игрок. Делёж запоминаем, чтобы
			-- остальные получили свои монеты из этого же расчёта
			campGold = function(i)
				local camp = realCamp(b, i)
				if not camp then
					return nil
				end
				camp.goldSplit = deps.Creeps.goldSplit(camp, b)
				return camp.goldSplit.bots[b] or 0
			end,
			sit = function(lane)
				local ok = deps.LaneDefense.botSit(side, lane, b.gunner)
				b.lane = ok and lane or nil
				return ok
			end,
			stand = function()
				b.lane = nil
				deps.LaneDefense.botStand(side, b.gunner)
			end,
			fortify = function(lane)
				deps.LaneDefense.botFortify(m, side, lane)
			end,
			horn = function()
				return deps.horn(side, slot)
			end,
			-- кэмп уже бьёт другой бот этой стороны или игрок: герои расходятся по разным кэмпам
			taken = function(i)
				local camp = realCamp(b, i)
				if camp and deps.Creeps.playerFights(camp) then
					return true
				end
				for _, other in pairs(bots) do
					local t = other ~= b and other.side == side and other.brain and other.brain.task
					if t and t.kind == "farm" and t.camp == i then
						return true
					end
				end
				return false
			end,
		},
	})
	if hero then
		Brain.addXp(b.brain, hero.xp or 0)
		b.brain.shards = hero.shards or 0
	end
	b.model, b.root, b.title, b.doing, b.tracks = buildModel(side, b.brain)
	b.from = stand(b.model, b.brain.pos.x, b.brain.pos.z)
	b.to = b.from
	b.alpha = 1
	b.nextSwing = 0
	b.skills = BotSkills.pick(b.brain.class, b.brain.level or 1, {}) -- варианты способностей класса
	b.skillReady = {}
	for slot, v in pairs(b.skills) do
		b.model:SetAttribute("Skill_" .. slot, v)
	end
	bots[key] = b
	setTag(b)
	m.botSides = m.botSides or {}
	m.botSides[side] = difficulty
	if not heartbeat then
		-- плавное движение между шагами матча (шаг 0,1 с)
		heartbeat = RunService.Heartbeat:Connect(function(dt)
			for _, bb in pairs(bots) do
				if bb.root and bb.root.Parent then
					bb.alpha = math.min(1, bb.alpha + dt / 0.1)
					local pos = bb.from:Lerp(bb.to, bb.alpha)
					local look = bb.face or (bb.to - bb.from)
					look = Vector3.new(look.X, 0, look.Z)
					local cf = look.Magnitude > 0.05 and CFrame.lookAt(pos, pos + look) or CFrame.new(pos) * bb.root.CFrame.Rotation
					bb.model:PivotTo(cf)
				end
			end
		end)
	end
	return b
end

-- Убрать бота с места slot стороны side; без slot — всех ботов стороны
function BotHero.remove(side, slot)
	if not slot then
		for _, b in ipairs(botsOf(side)) do
			BotHero.remove(side, b.slot)
		end
		return
	end
	local key = keyOf(side, slot)
	local b = bots[key]
	if not b then
		return
	end
	bots[key] = nil
	b.gone = true -- его урон по кэмпам больше не в счёт: золото делят те, кто остался (Creeps.goldSplit)
	if deps and deps.LaneDefense then
		deps.LaneDefense.botStand(side, b.gunner)
	end
	if b.model then
		b.model:Destroy()
	end
end

function BotHero.stop(m)
	for _, b in pairs(bots) do
		BotHero.remove(b.side, b.slot)
	end
	if heartbeat then
		heartbeat:Disconnect()
		heartbeat = nil
	end
	if m then
		m.botSides = nil
	end
end

-- Сменить сложность уже стоящих ботов стороны: герой, опыт и карман остаются
function BotHero.setLevel(m, side, difficulty)
	for _, b in ipairs(botsOf(side)) do
		Brain.setLevel(b.brain, difficulty)
		setTag(b) -- подпись над героем
		m.botSides[side] = difficulty
	end
end

-- Есть ли бот на стороне side (с slot — на этом месте)
function BotHero.has(side, slot)
	if slot then
		return bots[keyOf(side, slot)] ~= nil
	end
	return #botsOf(side) > 0
end

-- Сколько ботов на стороне side
function BotHero.count(side)
	return #botsOf(side)
end

-- Начало хода: герои всех ботов стороны на своей базе (как и герои игроков)
function BotHero.sendHome(side)
	for _, b in ipairs(botsOf(side)) do
		Brain.sendHome(b.brain)
		local p = stand(b.model, b.brain.pos.x, b.brain.pos.z)
		b.from, b.to, b.alpha = p, p, 1
		if b.model then
			b.model:PivotTo(CFrame.new(p))
		end
	end
end

-- Опыт герою бота (армия снесла вражескую башню)
-- Золото в карман героя бота (снесённая башня): донесёт до казны сам
-- (каждому боту стороны, как и каждому игроку стороны)
function BotHero.addPocket(side, amount)
	if not amount or amount <= 0 then
		return
	end
	for _, b in ipairs(botsOf(side)) do
		b.brain.pocket += amount
	end
end

function BotHero.addXp(side, amount)
	if not amount or amount <= 0 then
		return
	end
	for _, b in ipairs(botsOf(side)) do
		Brain.addXp(b.brain, amount)
	end
end

-- Где сейчас герой бота (для мини-карты), nil — героя нет
function BotHero.position(side, slot)
	local b = slot and bots[keyOf(side, slot)] or botsOf(side)[1]
	return b and b.root and b.root.Position or nil
end

-- Где все герои-боты стороны (для мини-карты): список Vector3
function BotHero.positions(side)
	local list = {}
	for _, b in ipairs(botsOf(side)) do
		if b.root then
			table.insert(list, b.root.Position)
		end
	end
	return list
end

-- Мозг бота стороны side (для проверок)
function BotHero.brain(side, slot)
	local b = slot and bots[keyOf(side, slot)] or botsOf(side)[1]
	return b and b.brain
end

------------------------------------------------------------------
-- Шаг
------------------------------------------------------------------
function BotHero.tick(m, dt)
	for _, b in pairs(bots) do
		local side = b.side
		local brain = b.brain
		local st = m.armies and m.armies[side]
		-- кэмп бота зачистил игрок: мозг узнаёт и выбирает другой. И тот, который бот сейчас бьёт, тоже:
		-- бот последнего зверя не добивает до конца таймера, так что пустой кэмп значит — добил игрок,
		-- и награды бот не получает (отчёт dot 30)
		for i, cs in ipairs(brain.camps) do
			if cs.alive then
				local camp = realCamp(b, i)
				if camp and camp.clearedAt then
					Brain.campGone(brain, i, camp.goldSplit and camp.goldSplit.bots[b] or 0) -- своя доля, а не общая всех ботов
				elseif camp and camp.spawnTurn then
					-- звери вернулись домой и вылечились: недобитый ботом кэмп снова целый
					b.heals = b.heals or {}
					if b.heals[i] ~= camp.heals then
						b.heals[i] = camp.heals
						local t = brain.task
						if not (t and t.kind == "farm" and t.camp == i) then
							cs.hp = nil
						end
					end
					cs.spawnTurn = camp.spawnTurn -- сила кэмпа — та, с которой он появился в мире (бот-заместитель тоже знает)
				end
			end
		end
		Brain.update(brain, dt, {
			-- кэмпы возвращаются уже в передышку (BattleTurn = следующий ход), как у Creeps.onTurn
			turn = workspace:GetAttribute("BattleTurn") or m.turn,
			phase = m.phase,
			-- секунд до конца хода: остаток волны и волны, которые ещё выйдут
			left = m.phase == "battle" and m.deadline and m.waveInTurn
				and math.max(0, m.deadline - os.clock()) + ((m.wavesInTurn or m.waveInTurn) - m.waveInTurn) * Config.Army.waveEvery or nil,
			lanes = lanesView(m, side, b),
			treasury = st and st.treasury or 0,
			nextPrice = st and deps.Army.nextPrice(st) or nil,
			hornAllowed = deps.Sim.hornBlock(m, side, b.slot, workspace:GetServerTimeNow()) == nil,
			hornOn = deps.Sim.hornOn(m, side),
		})
		-- куда встать фигуре
		local task = brain.task
		local target = stand(b.model, brain.pos.x, brain.pos.z)
		b.face = nil
		local swinging = false
		if task and not brain.path then
			if task.kind == "farm" then
				local at = hitCamp(b, task.camp, dt)
				if at then
					local dir = Vector3.new(at.X - target.X, 0, at.Z - target.Z)
					local keep = b.model:FindFirstChild("Orb") and 16 or 5 -- маг с посохом бьёт издалека
					if dir.Magnitude > keep + 1 then
						target += dir.Unit * (dir.Magnitude - keep)
						target = stand(b.model, target.X, target.Z)
					end
					b.face = dir
					swinging = true
				end
			elseif task.kind == "cannon" and b.lane then
				local seat = deps.LaneDefense.seat(side, b.lane, b.gunner)
				if seat then
					target = seat.Position
					b.face = seat.LookVector
				end
			end
		end
		b.from = b.model:GetPivot().Position
		b.to = target
		b.alpha = 0
		play(b, "walk", brain.path ~= nil)
		-- новые способности открываются с уровнем, как у игрока
		BotSkills.pick(brain.class, brain.level or 1, b.skills)
		for slot, v in pairs(b.skills) do
			if b.model:GetAttribute("Skill_" .. slot) ~= v then
				b.model:SetAttribute("Skill_" .. slot, v)
			end
		end
		if swinging and os.clock() >= b.nextSwing then
			b.nextSwing = os.clock() + 0.7
			b.swings = (b.swings or 0) + 1
			b.model:SetAttribute("Swing", ((b.swings - 1) % 3 + 1) .. ":" .. b.swings) -- серия из трёх, как у игрока
			local at = b.face and (b.root.Position + b.face) or nil
			if at then
				if b.model:FindFirstChild("Orb") then
					staffBolt(b, at) -- маг бьёт издалека
				end
				local slot, sk, cd = BotSkills.next(brain.class, brain.level or 1, b.skills, b.skillReady, os.clock())
				if slot then
					-- не чаще перезарядки, и не каждую: бот «думает» между способностями
					b.skillReady[slot] = os.clock() + cd * 1.25
					pcall(castFx, b, slot, sk, at)
				end
			end
		end
		setTag(b)
	end
end

-- Выбор уровня армии ботом стороны side
-- theirs — шкалы врага, которые бот видит
function BotHero.pick(m, side, level, theirs)
	local b = botsOf(side)[1] -- выбирает бот первого места
	if not b then
		return nil
	end
	local A = Config.Army
	return Brain.pick(b.brain, level, A.levels[level].options, deps.Army.scales(m.armies[side]), theirs)
end

return BotHero
