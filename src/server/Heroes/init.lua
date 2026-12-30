-- ModuleScript "Heroes" -> ServerScriptService.Server
-- Герой игрока: меч, здоровье, удары и тычки, спринт, смерть и возрождение у алтаря.
-- Клиент (HeroCombat.client.lua) рисует взмах сразу и сам находит, по кому попал.
-- Сервер проверяет темп ударов, дистанцию и направление, считает урон и решает, кого куда отбросить.
-- Числа лежат в Config.Hero, правила — в Shared.HeroCombat.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Combat = require(Shared:WaitForChild("HeroCombat")).new(Config)
local Levels = require(Shared:WaitForChild("HeroLevels")).new(Config)
local Upgrades = require(Shared:WaitForChild("HeroUpgrades")).new(Config)
local Geo = require(Shared:WaitForChild("MapGeo")).new(Config)
local Rewards = require(Shared:WaitForChild("Rewards"))
local ShopList = require(Shared:WaitForChild("ShopList"))
local HeroMotion = require(Shared:WaitForChild("HeroMotion"))
local HandGrip = require(Shared:WaitForChild("HandGrip"))
local Motion = HeroMotion.new(Config)
local Creeps = require(script.Creeps)
local Skills = require(script.Skills)
local OgreFight = require(script.Parent:WaitForChild("OgreFight"))
local Sight = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Sight")) -- общая с клиентом: посох видит укрытие одинаково

local H = Config.Hero
local AC = Config.Army
local GC = Config.Goblin
local Heroes = {}
Heroes.Creeps = Creeps -- бот-соперник (Server/BotHero) рубит кэмпы своей стороны

-- Колбэки режима «Главнокомандующий», их задаёт BattleServer:
-- onDeposit(player, side, amount) — золото из кармана ушло в казну стороны
Heroes.onDeposit = nil
-- onCampCleared(players) — лагерь зачищен, players — все игроки, кто бил его и получил долю (статистика)
Heroes.onCampCleared = nil
Heroes.onHeroDied = nil -- (player) герой погиб: BattleServer роняет знамя армии
Heroes.onTeleport = nil -- (player) героя переносят: BattleServer поднимает его из-за пушки
local soldiers = nil -- солдаты на линиях: { near, get, damage }, их даёт BattleServer

------------------------------------------------------------------
-- Remote-события
------------------------------------------------------------------
local remotes = Instance.new("Folder")
remotes.Name = "HeroRemotes"
remotes.Parent = ReplicatedStorage

local function makeRemote(name)
	local r = Instance.new("RemoteEvent")
	r.Name = name
	r.Parent = remotes
	return r
end

local AttackEvent = makeRemote("Attack") -- клиент -> сервер: kind, цели, { falling, sprint, look = { x, z } }
local ActionEvent = makeRemote("Action") -- клиент -> сервер: "potion" / "breakFree"
local HitEvent = makeRemote("Hit") -- сервер -> все: попадание для эффектов
local KnockEvent = makeRemote("Knock") -- сервер -> жертва: { velocity, duration, stun } или { cancel = true }: снять толчок после переноса
local ShopEvent = makeRemote("Shop") -- клиент -> сервер: id товара в лавке гоблина
local SkillEvent = makeRemote("Skill") -- клиент -> сервер: ("use", слот, точка прицела) / ("pick", слот, "A"|"B")
local ClassEvent = makeRemote("ChooseClass") -- клиент -> сервер: класс героя перед матчем
local StaffEvent = makeRemote("StaffBolt") -- сервер -> все: заряд посоха мага летит (attacker, from, to, big, forks): big — третий удар серии, forks — точки остальных задетых. Копия и бот: attacker = nil, а чей заряд (для звука) — шестым, who

------------------------------------------------------------------
-- Состояние героев
------------------------------------------------------------------
local state = {} -- [Player] = { ... }

local function stateOf(player)
	local st = state[player]
	if not st then
		st = {
			lastAttack = -math.huge,
			combo = 0,
			chargeStart = nil,
			blocking = false,
			invulnUntil = 0,
			lastDodge = -math.huge,
			stunUntil = 0,
			knockImmuneUntil = 0,
			hitBy = {}, -- [кто ударил] = время
		}
		state[player] = st
	end
	return st
end

local function aliveHumanoid(character)
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	if hum and hum.Health > 0 then
		return hum
	end
	return nil
end

local function rootOf(model)
	return model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart
end

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local classOf = Motion.classOf -- только «mage», «rogue», «necro», без служебных полей таблицы классов
Heroes.classOf = classOf

-- Лимит частых запросов: ведро на burst запросов, пополняется rate в секунду.
-- Честный игрок до него не доходит, а поток поддельных событий срезается.
local buckets = {} -- [имя] = { [Player] = { tokens, at } }
local function allow(name, player, rate, burst)
	local list = buckets[name]
	if not list then
		list = {}
		buckets[name] = list
	end
	local now = os.clock()
	local b = list[player]
	if not b then
		b = { tokens = burst, at = now }
		list[player] = b
	end
	b.tokens = math.min(burst, b.tokens + (now - b.at) * rate)
	b.at = now
	if b.tokens < 1 then
		return false
	end
	b.tokens -= 1
	return true
end

local function unitOr(v, fallback)
	if v.Magnitude < 1e-3 then
		return fallback
	end
	return v.Unit
end

------------------------------------------------------------------
-- Меч: собирается из деталей и крепится к правой руке
------------------------------------------------------------------
local function part(name, size, color, material)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.Metal
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = false
	return p
end

-- Место меча в кисти: рукоять в ладони, клинок смотрит вперёд, пока рука опущена
local function swordC0(hand)
	return CFrame.new(HandGrip.point(hand)) * CFrame.Angles(math.rad(-90), 0, 0)
end

local function weldToHand(grip, hand)
	local old = grip:FindFirstChild("HandWeld")
	if old then
		old:Destroy()
	end
	local weld = Instance.new("Weld")
	weld.Name = "HandWeld"
	weld.Part0 = hand
	weld.Part1 = grip
	weld.C0 = swordC0(hand)
	-- меч сначала в кулак, потом сварка: иначе он собирался у начала координат и сварка тянула руку туда
	local model = grip.Parent
	if model and model:IsA("Model") and model.PrimaryPart == grip then
		model:PivotTo(hand.CFrame * weld.C0)
	else
		grip.CFrame = hand.CFrame * weld.C0
	end
	weld.Parent = grip
end

-- Посох мага (решение ilias: у мага дальняя атака, и это должно быть видно). Держится стоймя, навершие —
-- светящийся фиолетовый шар: из него вылетает заряд. Модель зовётся так же, HeroSword, чтобы её
-- находили перенос к алтарю, Испытания и лавка, но детали названы иначе: скины меча его не перекрашивают.
local function staffC0(character, hand)
	return CFrame.new(HandGrip.point(hand) + Vector3.new(0, HandGrip.staffLift(character, hand), 0))
end

local function buildStaff(character, hand)
	local staff = Instance.new("Model")
	staff.Name = "HeroSword"
	staff:SetAttribute("Weapon", "staff")
	local c = Config.HeroClasses.mage.weapon.gem
	local glow = Color3.fromRGB(c[1], c[2], c[3])
	-- Ось посоха — +Y: кулак в нуле, древко ниже и выше
	local shaft = part("Shaft", Vector3.new(0.28, 5.6, 0.28), Color3.fromRGB(84, 56, 38), Enum.Material.Wood)
	shaft.CFrame = CFrame.new(0, 1.2, 0)
	shaft.Parent = staff
	local ring = part("Ring", Vector3.new(0.55, 0.25, 0.55), Color3.fromRGB(196, 160, 82))
	ring.CFrame = CFrame.new(0, 3.85, 0)
	ring.Parent = staff
	local orb = part("Orb", Vector3.new(0.85, 0.85, 0.85), glow, Enum.Material.Neon)
	orb.Shape = Enum.PartType.Ball
	orb.CFrame = CFrame.new(0, 4.4, 0)
	orb.Parent = staff
	local light = Instance.new("PointLight")
	light.Color = glow
	light.Range = 8
	light.Brightness = 1.5
	light.Parent = orb
	for _, p in ipairs({ ring, orb }) do
		local w = Instance.new("WeldConstraint")
		w.Part0 = shaft
		w.Part1 = p
		w.Parent = p
	end
	staff.PrimaryPart = shaft
	local weld = Instance.new("Weld")
	weld.Name = "HandWeld"
	weld.Part0 = hand
	weld.Part1 = shaft
	-- стоймя, пока рука опущена; вперёд, когда маг колдует. Кулак ниже середины древка на 1,2
	weld.C0 = staffC0(character, hand)
	weld.C1 = CFrame.new(0, -1.2, 0)
	staff:PivotTo(hand.CFrame * weld.C0 * weld.C1:Inverse()) -- посох сразу в кулак, как и меч
	weld.Parent = shaft
	return staff
end

local function wantsStaff(character)
	local player = Players:GetPlayerFromCharacter(character)
	local HC = Config.HeroClasses
	local c = player and player:GetAttribute("HeroClass")
	local cls = c and table.find(HC.order, c) and HC[c]
	return cls and cls.weapon and cls.weapon.ranged == true or false
end

-- Меч в правой руке. Вызывается при появлении и всякий раз, когда рука сменилась:
-- у новых аватаров Roblox примерно через полсекунды после появления пересобирает тело
-- (новые суставы AnimationConstraint), старая рука удаляется, и меч надо приварить к новой.
local function giveSword(character)
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	if not hand then
		return
	end
	local existing = character:FindFirstChild("HeroSword")
	local staff = wantsStaff(character)
	if existing and (existing:GetAttribute("Weapon") == "staff") ~= staff then
		existing:Destroy() -- класс сменился: меч на посох или обратно
		existing = nil
	end
	if staff then
		if existing and existing.PrimaryPart then
			local weld = existing.PrimaryPart:FindFirstChild("HandWeld")
			if not weld or weld.Part0 ~= hand then
				existing:Destroy()
			else
				weld.C0 = staffC0(character, hand) -- тело могло сменить размер: ладонь теперь в другом месте
				return
			end
		elseif existing then
			existing:Destroy()
		end
		buildStaff(character, hand).Parent = character
		return
	end
	if existing and existing.PrimaryPart then
		local weld = existing.PrimaryPart:FindFirstChild("HandWeld")
		if not weld or weld.Part0 ~= hand then
			weldToHand(existing.PrimaryPart, hand)
		else
			weld.C0 = swordC0(hand)
		end
		return
	elseif existing then
		existing:Destroy()
	end
	local sword = Instance.new("Model")
	sword.Name = "HeroSword"

	-- Ось меча — +Y: рукоять в нуле, клинок выше
	local grip = part("Grip", Vector3.new(0.3, 1.1, 0.3), Color3.fromRGB(92, 60, 36), Enum.Material.Wood)
	grip.CFrame = CFrame.new()
	grip.Parent = sword
	local guard = part("Guard", Vector3.new(1.3, 0.22, 0.35), Color3.fromRGB(150, 120, 60))
	guard.CFrame = CFrame.new(0, 0.62, 0)
	guard.Parent = sword
	local blade = part("Blade", Vector3.new(0.32, 3.4, 0.1), Color3.fromRGB(205, 210, 218))
	blade.CFrame = CFrame.new(0, 2.43, 0)
	blade.Parent = sword
	local pommel = part("Pommel", Vector3.new(0.4, 0.3, 0.4), Color3.fromRGB(150, 120, 60))
	pommel.CFrame = CFrame.new(0, -0.65, 0)
	pommel.Parent = sword
	for _, p in ipairs({ guard, blade, pommel }) do
		local w = Instance.new("WeldConstraint")
		w.Part0 = grip
		w.Part1 = p
		w.Parent = p
	end
	sword.PrimaryPart = grip
	weldToHand(grip, hand)
	sword.Parent = character
end

------------------------------------------------------------------
-- Алтарь возрождения во дворе каждой базы
------------------------------------------------------------------
local altarFolder = Instance.new("Folder")
altarFolder.Name = "HeroAltars"
altarFolder.Parent = workspace

local function facingOf(side)
	return side == 1 and 1 or -1
end

-- Земля под точкой (Ground.floor не видит ботов, бойцов, существ и сами алтари)
local groundY = require(script.Parent:WaitForChild("Ground")).floor
local ViewBlock = require(script.Parent:WaitForChild("Visuals"):WaitForChild("ViewBlock"))

-- HD-модель вместо старой из деталей (алтарь расы, казна с монетами): старые детали остаются невидимыми,
-- на них держатся столкновения, PrimaryPart, подписи и места, к которым привязаны другие скрипты.
-- Нет модели (не загрузилась, HD выключены, у расы своего алтаря нет) — остаётся старый вид.
local HDModels, VisualsRef
local function dressHD(model, name, origin, box, hide)
	if not HDModels then
		local ok, mod = pcall(function()
			return require(script.Parent:WaitForChild("Visuals"):WaitForChild("HDModels"))
		end)
		HDModels = ok and mod or false
	end
	local hd = HDModels and HDModels.fitNamed(name, origin, box, model)
	if not hd then
		return false
	end
	hd.Name = "HD"
	for _, d in ipairs(model:GetChildren()) do
		if d:IsA("BasePart") and (not hide or hide[d.Name]) then
			d.Transparency = 1
			d.CastShadow = false
		end
	end
	return true
end

-- Раса стороны в матче (замки строит Visuals): по ней выбирается алтарь
local function sideRace(side)
	if VisualsRef == nil then
		local ok, mod = pcall(function()
			return require(script.Parent:WaitForChild("Visuals"))
		end)
		VisualsRef = ok and mod or false
	end
	return VisualsRef and VisualsRef.sideRace and VisualsRef.sideRace[side]
end

local function altarPosition(side)
	local f = facingOf(side)
	local x = -f * (Config.Map.CitadelX - H.altarForward)
	return x, 0
end

-- стол алтаря расы: глубина, ширина, сдвиг назад от середины (модели из Tripo, скрипт pravka_altarey.py)
local ALTAR_TOP = {
	Kingdom = { 2.5, 5, 0.1 },
	Midnight = { 2, 4.4, 0 },
	Temple = { 2, 4.6, 0.1 },
	Pirates = { 3, 5.6, 0.1 },
}

local function buildAltar(side)
	local old = altarFolder:FindFirstChild("Altar" .. side)
	if old then
		old:Destroy()
	end
	local x, z = altarPosition(side)
	local y = groundY(x, z)
	local model = Instance.new("Model")
	model.Name = "Altar" .. side
	local stone = Color3.fromRGB(120, 118, 112)
	local base = Instance.new("Part")
	base.Name = "Base"
	base.Anchored = true
	base.Size = Vector3.new(6, 1, 6)
	base.CFrame = CFrame.new(x, y + 0.5, z)
	base.Material = Enum.Material.Slate
	base.Color = stone
	base.Parent = model
	local pillar = Instance.new("Part")
	pillar.Name = "Pillar"
	pillar.Anchored = true
	pillar.Size = Vector3.new(2.2, 3, 2.2)
	pillar.CFrame = CFrame.new(x, y + 2.5, z)
	pillar.Material = Enum.Material.Slate
	pillar.Color = stone
	pillar.Parent = model
	-- свет цвета стороны из невидимой точки; кристаллов над алтарями нет (ilias, 27.12.2026: «не нужны»)
	local glow = Instance.new("Part")
	glow.Name = "Glow"
	glow.Anchored = true
	glow.CanCollide = false
	glow.CanTouch = false
	glow.CanQuery = false
	glow.CastShadow = false
	glow.Transparency = 1
	glow.Size = Vector3.new(0.5, 0.5, 0.5)
	glow.CFrame = CFrame.new(x, y + 6.4, z)
	glow.Parent = model
	local light = Instance.new("PointLight")
	light.Color = side == 1 and Color3.fromRGB(90, 150, 255) or Color3.fromRGB(255, 90, 80)
	light.Range = 16
	light.Brightness = 1.5
	light.Parent = glow
	model.PrimaryPart = base
	local race = sideRace(side)
	if race then
		local f = facingOf(side)
		local at = Vector3.new(x, y, z)
		-- алтарь расы лицом к воротам, как сундук казны
		if dressHD(model, "Altar_" .. race, CFrame.lookAt(at, at + Vector3.new(f, 0, 0)), { 7, 6, 7 }) then
			-- твёрдым остаётся весь стол, а не столбик посередине: иначе герой входит в него
			local top = ALTAR_TOP[race] or ALTAR_TOP.Midnight
			pillar.Size = Vector3.new(top[1], 2.2, top[2])
			pillar.CFrame = CFrame.new(x - f * top[3], y + 2, z)
		end
	end
	-- камера может оказаться и за алтарём (её поворот игрок выбирает сам): тогда он прозрачен, как постройки у лагерей
	ViewBlock.mark(model, CFrame.new(x, y, z))
	model.Parent = altarFolder
	Heroes.buildTreasury(side)
	Heroes.buildGoblin(side)
	return model
end

------------------------------------------------------------------
-- Казна: сундук рядом с алтарём. Герой зажимает кнопку, и золото из кармана уходит в армию.
------------------------------------------------------------------
function Heroes.treasuryPosition(side)
	local x, z = altarPosition(side)
	z += AC.treasuryOffset
	return Vector3.new(x, groundY(x, z), z)
end

function Heroes.buildTreasury(side)
	local old = altarFolder:FindFirstChild("Treasury" .. side)
	if old then
		old:Destroy()
	end
	local pos = Heroes.treasuryPosition(side)
	local f = facingOf(side)
	local model = Instance.new("Model")
	model.Name = "Treasury" .. side
	local wood = Color3.fromRGB(110, 72, 40)
	local gold = Color3.fromRGB(240, 196, 70)
	local cf = CFrame.lookAt(pos, pos + Vector3.new(f, 0, 0))
	local function add(name, size, offset, color, material)
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.Size = size
		p.CFrame = cf * CFrame.new(offset)
		p.Color = color
		p.Material = material
		p.Parent = model
		return p
	end
	local box = add("Chest", Vector3.new(5, 3, 3.4), Vector3.new(0, 1.5, 0), wood, Enum.Material.WoodPlanks)
	add("Lid", Vector3.new(5.2, 0.8, 3.6), Vector3.new(0, 3.4, 0), wood, Enum.Material.WoodPlanks)
	add("Band", Vector3.new(5.3, 0.4, 3.7), Vector3.new(0, 2.6, 0), gold, Enum.Material.Metal)
	local coins = add("Coins", Vector3.new(4.2, 0.6, 2.8), Vector3.new(0, 3.95, 0), gold, Enum.Material.Neon)
	coins.CanCollide = false
	local light = Instance.new("PointLight")
	light.Color = gold
	light.Range = 12
	light.Brightness = 1.2
	light.Parent = coins
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(160, 30)
	gui.StudsOffset = Vector3.new(0, 6, 0)
	gui.AlwaysOnTop = false
	gui.MaxDistance = 80
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Text = "Казна армии"
	text.TextColor3 = gold
	text.TextStrokeTransparency = 0.3
	text.Font = Enum.Font.GothamBold
	text.TextScaled = true
	text.Parent = gui
	gui.Parent = box
	model.PrimaryPart = box
	-- сундук с горой монет и мешками из облака (пошире старого сундука, подпись «Казна армии» остаётся)
	dressHD(model, "Treasury_Coins", cf, { 6.5, 4.5, 6.5 })
	model.Parent = altarFolder
	return model
end

------------------------------------------------------------------
-- Лавка гоблина: по другую сторону алтаря от казны. Куски реликвии меняются на снаряжение.
------------------------------------------------------------------
function Heroes.goblinPosition(side)
	local x, z = altarPosition(side)
	z += GC.offset
	return Vector3.new(x, groundY(x, z), z)
end

function Heroes.buildGoblin(side)
	local old = altarFolder:FindFirstChild("Goblin" .. side)
	if old then
		old:Destroy()
	end
	local pos = Heroes.goblinPosition(side)
	local f = facingOf(side)
	local cf = CFrame.lookAt(pos, pos + Vector3.new(f, 0, 0))
	local model = Instance.new("Model")
	model.Name = "Goblin" .. side
	local skin = Color3.fromRGB(110, 160, 70)
	local cloth = Color3.fromRGB(120, 70, 120)
	local function add(name, size, offset, color, material, shape)
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.Size = size
		p.CFrame = cf * offset
		p.Color = color
		p.Material = material or Enum.Material.SmoothPlastic
		if shape then
			p.Shape = shape
		end
		p.Parent = model
		return p
	end
	-- прилавок и сам гоблин за ним
	local counter = add("Counter", Vector3.new(6, 2.6, 2), CFrame.new(0, 1.3, -1.5), Color3.fromRGB(110, 72, 40), Enum.Material.WoodPlanks)
	add("Cloth", Vector3.new(6.2, 0.2, 2.2), CFrame.new(0, 2.7, -1.5), cloth, Enum.Material.Fabric)
	add("Body", Vector3.new(1.8, 2.2, 1.2), CFrame.new(0, 2.6, 0.6), cloth, Enum.Material.Fabric)
	local head = add("Head", Vector3.new(1.6, 1.4, 1.4), CFrame.new(0, 4.4, 0.6), skin)
	add("EarL", Vector3.new(1.2, 0.3, 0.3), CFrame.new(-1.1, 4.6, 0.6) * CFrame.Angles(0, 0, math.rad(20)), skin)
	add("EarR", Vector3.new(1.2, 0.3, 0.3), CFrame.new(1.1, 4.6, 0.6) * CFrame.Angles(0, 0, math.rad(-20)), skin)
	add("Nose", Vector3.new(0.4, 0.4, 0.7), CFrame.new(0, 4.3, -0.2), skin)
	-- руки: ими гоблин машет, потирает ладони и подбрасывает монету (движения на клиенте, GoblinLife)
	add("ArmL", Vector3.new(0.5, 1.6, 0.5), CFrame.new(-1.15, 2.8, 0.6), skin)
	add("ArmR", Vector3.new(0.5, 1.6, 0.5), CFrame.new(1.15, 2.8, 0.6), skin)
	add("Relic", Vector3.new(0.8, 0.8, 0.8), CFrame.new(-1.8, 3.2, -1.5) * CFrame.Angles(0.6, 0.6, 0), Color3.fromRGB(190, 140, 255), Enum.Material.Neon)
	add("Potion", Vector3.new(0.6, 0.9, 0.6), CFrame.new(1.8, 3.2, -1.5), Color3.fromRGB(230, 60, 70), Enum.Material.Glass)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "GoblinShop"
	prompt.ActionText = "Лавка"
	prompt.ObjectText = "Гоблин: снаряжение за реликвии"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = GC.radius
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt:SetAttribute("Side", side)
	prompt.Parent = counter
	model.PrimaryPart = counter
	-- пустая лавка-навес из облака вместо прилавка из деталей; гоблин из деталей стоит внутри за её прилавком
	-- (Counter остаётся невидимым: на нём кнопка «Лавка» и оси движений GoblinLife)
	if dressHD(model, "Shop_Goblin_Empty", cf, { 7.7, 7, 7.7 }, { Counter = true, Cloth = true }) then
		-- прилавок навеса ниже и глубже, чем у лавки из деталей: её товар висел над ним кубами (Studio, 552366b).
		-- Вместо него две склянки на досках прилавка (верх 2.0); модели реликвии в игре нет
		model.Relic:Destroy()
		model.Potion:Destroy()
		for _, b in ipairs({ { 1.9, 1.1, -14 }, { 1.05, 0.8, 20 } }) do -- x, рост, поворот
			local flask = HDModels.fitNamed("Reward_Elixir", cf * CFrame.new(b[1], 2.02, -1.7) * CFrame.Angles(0, math.rad(b[3]), 0), { 2, b[2], 2 }, model)
			if flask then
				flask.Name = "Flask"
			end
		end
	end
	-- HD-продавец со скелетом (Goblin_Merchant, tools/hdcloud/goblin-rig.json) вместо гоблина из деталей:
	-- стоит за прилавком лицом к покупателю, руки, голову и уши двигает клиент (GoblinLife) через кости.
	-- Не загрузился — остаётся гоблин из деталей.
	if not HDModels then
		local ok, mod = pcall(function()
			return require(script.Parent:WaitForChild("Visuals"):WaitForChild("HDModels"))
		end)
		HDModels = ok and mod or false
	end
	local seller = HDModels and HDModels.fitNamed("Goblin_Merchant", cf * CFrame.new(0, 0, 0.6), { 6, 5.2, 6 }, model) -- ростом 5.2: ширину задаёт рост (с разведёнными руками гоблин шире 2.6, и рост падал до 3.7, ниже прилавка)
	if seller then
		seller.Name = "Seller"
		for _, n in ipairs({ "Body", "Head", "EarL", "EarR", "Nose", "ArmL", "ArmR" }) do
			local p = model:FindFirstChild(n)
			if p then
				p:Destroy()
			end
		end
	end
	model.Parent = altarFolder
	return model, head
end

-- Все прибавки героя вместе: класс, предметы из лавки гоблина (атрибуты Item_<id>), карточки усилений.
-- Итог уходит атрибутами игрока, их читают клиент (скорость, спринт, серия) и сервер (урон, броня, здоровье).
local function heroMaxHp(player)
	return Levels.maxHp(player:GetAttribute("HeroLevel") or 1, player:GetAttribute("HeroClass")) + (player:GetAttribute("BonusHp") or 0)
end

-- Поднять максимум здоровья, сохранив, сколько не хватает до полного
local function refreshMaxHp(player)
	local hum = aliveHumanoid(player.Character)
	if hum then
		local maxHp = heroMaxHp(player)
		hum.Health = math.clamp(hum.Health + (maxHp - hum.MaxHealth), 1, maxHp)
		hum.MaxHealth = maxHp
	end
end

local function applyItems(player)
	local cls = classOf(player:GetAttribute("HeroClass"))
	local armor, sword, skill, speed, attack, cd, stamina, hp = 0, 0, 0, 0, 1, 0, 0, 0
	for _, it in ipairs(GC.items) do
		if not it.stack and player:GetAttribute("Item_" .. it.id) then
			armor += it.armor or 0
			sword += it.sword or 0
			skill += it.skill or 0
			speed += it.speed or 0
			attack *= it.attackSpeed or 1
			cd += it.cd or 0
			stamina += it.stamina or 0
			hp += it.hp or 0
		end
	end
	local up = Upgrades.totals(Upgrades.split(player:GetAttribute("Upgrades")))
	sword += up.sword
	stamina += up.stamina
	hp += up.hp
	if cls and cls == Config.HeroClasses.rogue and player:GetAttribute("Skill_E") == "C" then
		stamina += cls.E.C.stamina -- Лёгкие ноги
	end
	if cls and cls.attackSpeed then
		attack *= cls.attackSpeed -- Ловкость: серия быстрее
	end
	local speedMult = (1 + speed) * (cls and cls.speedMult or 1)
	player:SetAttribute("Armor", armor > 0 and math.min(armor, 0.6) or nil)
	player:SetAttribute("SwordMult", sword > 0 and 1 + sword or nil)
	player:SetAttribute("SkillPower", skill > 0 and 1 + skill or nil)
	player:SetAttribute("SpeedMult", speedMult ~= 1 and speedMult or nil)
	player:SetAttribute("AttackSpeed", attack ~= 1 and attack or nil)
	player:SetAttribute("CdMult", cd > 0 and math.max(0.5, 1 - cd) or nil)
	player:SetAttribute("StaminaMult", stamina > 0 and 1 + stamina or nil)
	player:SetAttribute("BonusHp", hp > 0 and hp or nil)
	player:SetAttribute("ReachBonus", up.reach > 0 and up.reach or nil) -- «Дальний посох»: дальность посоха мага
	refreshMaxHp(player)
end
Heroes.applyStats = applyItems

-- Сколько вещей у игрока, на герое и купленных на базе: зелья места не занимают
local function carriedItems(player)
	local n = 0
	for _, it in ipairs(GC.items) do
		if not it.stack and (player:GetAttribute("Item_" .. it.id) or ShopList.count(player:GetAttribute("Stash"), it.id) > 0) then
			n += 1
		end
	end
	return n
end

-- Можно ли взять ещё этот товар: класс, место, не куплен ли уже. Возвращает причину отказа или nil.
local function cannotCarry(player, item)
	local stashed = ShopList.count(player:GetAttribute("Stash"), item.id)
	if item.class and item.class ~= (player:GetAttribute("HeroClass") or Config.HeroClasses.order[1]) then
		return "это предмет другого класса"
	elseif item.stack then
		return (player:GetAttribute("Potions") or 0) + stashed >= item.stack and "больше не унести" or nil
	elseif player:GetAttribute("Item_" .. item.id) or stashed > 0 then
		return "уже куплено"
	elseif carriedItems(player) >= GC.maxItems then
		return "больше " .. GC.maxItems .. " предметов не унести"
	end
	return nil
end

local function shopItem(id)
	for _, it in ipairs(GC.items) do
		if it.id == id then
			return it
		end
	end
	return nil
end

-- Товар попал к герою: с этой минуты действует
local function giveItem(player, item)
	if item.stack then
		player:SetAttribute("Potions", (player:GetAttribute("Potions") or 0) + 1)
	else
		player:SetAttribute("Item_" .. item.id, true)
		applyItems(player)
	end
end

-- Покупка в лавке: откуда угодно, пока хватает реликвий (правило ilias 27.12.2026). На своей базе вещь сразу на герое,
-- вдали ложится на базе (Stash) и ждёт, пока герой придёт. Возвращает причину отказа или nil.
function Heroes.buy(player, id)
	local item = shopItem(id)
	if not item then
		return "нет такого товара"
	end
	if not player:GetAttribute("MatchSide") or not workspace:GetAttribute("BattleTurn") or workspace:GetAttribute("MatchOver") then
		return "лавка открыта только во время матча" -- после итога не торгуют (отчёт dot 74)
	end
	local shards = player:GetAttribute("Shards") or 0
	if shards < item.price then
		return "не хватает реликвий"
	end
	local why = cannotCarry(player, item)
	if why then
		return why
	end
	if player:GetAttribute("AtBase") then
		giveItem(player, item)
	else
		local stash = ShopList.parse(player:GetAttribute("Stash"))
		table.insert(stash, id)
		player:SetAttribute("Stash", ShopList.text(stash))
	end
	if player:GetAttribute("Wish") == id then
		player:SetAttribute("Wish", nil)
	end
	player:SetAttribute("Shards", shards - item.price)
	return nil
end

-- Продажа гоблину за полцены (Config.Goblin.sellShare). Возвращает причину отказа или nil и выручку.
function Heroes.sell(player, id)
	local item = shopItem(id)
	if not item then
		return "это не продать"
	end
	local side = player:GetAttribute("MatchSide")
	local character = player.Character
	local root = character and rootOf(character)
	if not workspace:GetAttribute("BattleTurn") or workspace:GetAttribute("MatchOver") then
		return "лавка открыта только во время матча" -- после итога не торгуют (отчёт dot 74)
	end
	if not side or not root or not aliveHumanoid(character) then
		return "продавать можно только в матче"
	end
	local goblin = Heroes.goblinPosition(side)
	if (flat(root.Position - goblin)).Magnitude > GC.radius + 4 or math.abs(root.Position.Y - goblin.Y) > 12 then
		return "подойдите к гоблину"
	end
	if player:GetAttribute("Teleporting") then
		return "подождите, пока вас перенесут"
	end
	local refund = math.floor(item.price * (GC.sellShare or 0.5))
	if refund <= 0 then
		return "это гоблин не скупает" -- половина цены зелья меньше куска
	end
	if item.stack then
		local n = player:GetAttribute("Potions") or 0
		if n <= 0 then
			return "нечего продать"
		end
		player:SetAttribute("Potions", n - 1)
	else
		if not player:GetAttribute("Item_" .. id) then
			return "нечего продать"
		end
		player:SetAttribute("Item_" .. id, nil)
		applyItems(player)
	end
	player:SetAttribute("Shards", (player:GetAttribute("Shards") or 0) + refund)
	return nil, refund
end

-- Список покупок: в нём один товар (правило ilias). Новый заменяет прежний, тот же снимается.
-- Возвращает причину отказа или nil.
function Heroes.wish(player, id)
	local item = shopItem(id)
	if not item then
		return "нет такого товара"
	end
	if not player:GetAttribute("MatchSide") or not workspace:GetAttribute("BattleTurn") or workspace:GetAttribute("MatchOver") then
		return "лавка открыта только во время матча"
	end
	if player:GetAttribute("Wish") == id then
		player:SetAttribute("Wish", nil)
		return nil
	end
	local why = cannotCarry(player, item)
	if not why then
		player:SetAttribute("Wish", id)
	end
	return why
end

-- Ответ гоблина: движение за прилавком (GoblinLife) и надпись над героем со звуком кассы или отказа (клиент Audio)
local function goblinSays(player, note, refused)
	local shop = altarFolder:FindFirstChild("Goblin" .. tostring(player:GetAttribute("MatchSide")))
	if shop then
		shop:SetAttribute(refused and "RefuseAt" or "SaleAt", workspace:GetServerTimeNow())
	end
	local root = player.Character and rootOf(player.Character)
	if root then
		HitEvent:FireClient(player, { position = root.Position + Vector3.new(0, 3, 0), note = note, shop = refused and "no" or "ok" })
	end
end

local function boughtNote(player, item)
	return "куплено: " .. item.name .. (player:GetAttribute("AtBase") and "" or ", ждёт на базе")
end

-- Реликвий хватило на товар из списка — покупаем, где бы герой ни был
local function serveWish(player)
	local item = shopItem(player:GetAttribute("Wish"))
	if item and (player:GetAttribute("Shards") or 0) >= item.price and Heroes.buy(player, item.id) == nil then
		goblinSays(player, boughtNote(player, item))
	end
end

-- Герой на своей базе: забирает всё, что купил вдали
local function takeStash(player)
	local names = {}
	for _, id in ipairs(ShopList.parse(player:GetAttribute("Stash"))) do
		local item = shopItem(id)
		if item then
			giveItem(player, item)
			table.insert(names, item.name)
		end
	end
	player:SetAttribute("Stash", nil)
	if #names > 0 then
		Heroes.notify(player, "Забрали с базы: " .. table.concat(names, ", "))
	end
end

local lastBuyAt = {}
-- id — товар для покупки; "sell:<id>" — продать его гоблину за полцены; "wish:<id>" — отметить в списке покупок или снять
ShopEvent.OnServerEvent:Connect(function(player, id)
	local now = os.clock()
	if type(id) ~= "string" or #id > 64 then
		return
	end
	local wishId = string.match(id, "^wish:(.+)$")
	if wishId then
		if allow("wish", player, 10, 10) then
			local refused = Heroes.wish(player, wishId)
			if refused then
				Heroes.notify(player, refused)
			end
		end
		return
	end
	if now - (lastBuyAt[player] or 0) < 0.25 then
		return
	end
	lastBuyAt[player] = now
	local why, note
	local sellId = string.match(id, "^sell:(.+)$")
	if sellId then
		local refund
		why, refund = Heroes.sell(player, sellId)
		note = why or string.format("продано: +%d реликв.", refund)
	else
		why = Heroes.buy(player, id)
		note = why or boughtNote(player, shopItem(id))
	end
	goblinSays(player, note, why ~= nil)
end)

-- Короткая надпись над своим героем (видит только он)
function Heroes.notify(player, text)
	local root = player.Character and rootOf(player.Character)
	if root then
		HitEvent:FireClient(player, { position = root.Position + Vector3.new(0, 3, 0), note = text })
	end
end

function Heroes.setSoldiers(provider)
	soldiers = provider
	Skills.setSoldiers(provider)
end

-- Солдат стороны side погиб: его душа достаётся вражескому Повелителю мёртвых рядом (Skills.soulFrom)
Heroes.soulFrom = Skills.soulFrom

function Heroes.soldierProvider()
	return soldiers
end

-- Зелье лечения: +50% здоровья, носить можно до двух
function Heroes.drinkPotion(player)
	local n = player:GetAttribute("Potions") or 0
	local character = player.Character
	local hum = aliveHumanoid(character)
	local root = character and rootOf(character)
	if n <= 0 or not hum or not root or hum.Health >= hum.MaxHealth then
		return
	end
	if player:GetAttribute("Held") then
		return -- схвачен: руки заняты, а на геймпаде X и вырывается, и пил бы зелье (отчёт dot 388)
	end
	-- между зельями пауза: два флакона подряд почти полностью лечили
	local st = stateOf(player)
	local wait = (st.potionReadyAt or 0) - os.clock()
	if wait > 0 then
		HitEvent:FireClient(player, { position = root.Position + Vector3.new(0, 3, 0), note = string.format("зелье через %d с", math.ceil(wait)) })
		return
	end
	st.potionReadyAt = os.clock() + (GC.potionCooldown or 12)
	player:SetAttribute("PotionReadyAt", workspace:GetServerTimeNow() + (GC.potionCooldown or 12))
	player:SetAttribute("Potions", n - 1)
	hum.Health = math.min(hum.MaxHealth, hum.Health + hum.MaxHealth * GC.potionHeal)
	-- сколько вылечило, зелёной цифрой показывает клиент (HealShow)
end

------------------------------------------------------------------
-- Уровень героя, меч и класс
------------------------------------------------------------------
-- Удар меча героя сейчас: уровень, точильный камень
function Heroes.swordHit(player)
	return Levels.swordDamage(player:GetAttribute("HeroLevel") or 1) * (player:GetAttribute("SwordMult") or 1)
end

function Heroes.heal(player, amount)
	local character = player.Character
	local hum = aliveHumanoid(character)
	if hum and amount > 0 then
		hum.Health = math.min(hum.MaxHealth, hum.Health + amount)
	end
end

-- Цвет клинка по мечу
local function paintSword(player)
	local character = player.Character
	local sword = character and character:FindFirstChild("HeroSword")
	local blade = sword and sword:FindFirstChild("Blade")
	if blade then
		local s = Levels.sword(player:GetAttribute("HeroLevel") or 1)
		blade.Color = Color3.fromRGB(s.color[1], s.color[2], s.color[3])
		blade.Material = s.level >= 7 and Enum.Material.Neon or Enum.Material.Metal
	end
end

-- Опыт: при новом уровне растут здоровье и урон, на 4, 7 и 10 уровне новый меч
function Heroes.addXp(player, amount)
	local xp = (player:GetAttribute("XP") or 0) + amount
	player:SetAttribute("XP", xp)
	local old = player:GetAttribute("HeroLevel") or 1
	local new = Levels.levelFor(xp)
	if new <= old then
		return
	end
	player:SetAttribute("HeroLevel", new)
	player:SetAttribute("ClassOpen", nil) -- после первого уровня класс в матче уже не меняется
	if aliveHumanoid(player.Character) then
		refreshMaxHp(player)
	end
	paintSword(player)
	Skills.offerCards(player) -- новый уровень: карточка усиления или новая способность
	-- праздник (столб света, надпись, прибавка) каждый клиент рисует сам по атрибуту: LevelUpFX
end

-- Класс: бонусы Ловкости и Силы входят в общие прибавки героя
local function applyClass(player)
	applyItems(player)
end

-- Поставить класс и пересчитать героя: способности и предметы прошлого класса сбрасываются
local function changeClass(player, class)
	local hum = aliveHumanoid(player.Character)
	-- в матче и на Арене смена класса не лечит: доля здоровья остаётся прежней (отчёты dot 65 и 149)
	local share = hum and hum.MaxHealth > 0 and hum.Health / hum.MaxHealth or 1
	local inFight = player:GetAttribute("MatchSide") ~= nil or player:GetAttribute("InTrials") ~= nil
	player:SetAttribute("HeroClass", class)
	player:SetAttribute("ClassOpen", nil)
	Skills.reset(player)
	for _, it in ipairs(GC.items) do
		player:SetAttribute("Item_" .. it.id, nil) -- предметы прошлого класса не подходят
	end
	applyItems(player)
	hum = aliveHumanoid(player.Character)
	if hum then
		hum.Health = inFight and math.max(1, hum.MaxHealth * share) or hum.MaxHealth
		giveSword(player.Character) -- маг с посохом, остальные с мечом
	end
end

-- Есть ли такой класс ("mage", "rogue", "necro")
function Heroes.isClass(class)
	return type(class) == "string" and table.find(Config.HeroClasses.order, class) ~= nil
end

-- Класс, приехавший с другого сервера (лобби — комната матча): только вне матча и только настоящий.
-- Он важнее сохранённого в профиле (метка ClassBrought).
function Heroes.setClass(player, class)
	if not Heroes.isClass(class) or player:GetAttribute("MatchSide") then
		return
	end
	player:SetAttribute("ClassBrought", true)
	if player:GetAttribute("HeroClass") ~= class then
		changeClass(player, class)
	end
end

-- Класс из профиля, которым игрок играл в прошлый раз (ставит ProfileServer). Не трогает того, кто уже выбрал сам
-- (ClassPicked), приехал с классом, сражается или переносится в комнату.
function Heroes.restoreClass(player, class)
	if not Heroes.isClass(class) or player:GetAttribute("HeroClass") == class
		or player:GetAttribute("ClassPicked") or player:GetAttribute("ClassBrought")
		or player:GetAttribute("MatchSide") or player:GetAttribute("InTrials")
		or Heroes.classLocked and Heroes.classLocked(player) then
		return
	end
	changeClass(player, class)
end

-- Срок первой способности идёт с открытия её окна (класс выбран), а не с начала выбора класса: иначе тому, кто думал
-- над классом, на способность оставалось 4 с (проверка в Studio, e243f88). SkillPickUntil — время сервера, его видит SkillsUI
local function startSkillClock(player)
	if player:GetAttribute("MatchSide") and not player:GetAttribute("Skill_Q") and not player:GetAttribute("SkillPickUntil") then
		player:SetAttribute("SkillPickUntil", workspace:GetServerTimeNow() + Config.HeroClasses.skillTime)
	end
end

-- BattleServer: пока игрок переносится в комнату, класс уже записан в описании матча и не меняется
Heroes.classLocked = nil

local lastClassAt = {}
ClassEvent.OnServerEvent:Connect(function(player, class)
	if not classOf(class) then
		return -- только «mage», «rogue» или «necro»
	end
	if Heroes.classLocked and Heroes.classLocked(player) then
		return
	end
	if player:GetAttribute("MatchSide") then
		-- В матче класс можно выбрать только в начале, в окне выбора: пока открыт ClassOpen
		-- (герой 1 уровня ещё не выбрал первую способность в матче). Иначе класс меняется только между матчами.
		if not player:GetAttribute("ClassOpen") or (player:GetAttribute("HeroLevel") or 1) > 1 then
			return
		end
		if class == player:GetAttribute("HeroClass") then
			player:SetAttribute("ClassPicked", class)
			player:SetAttribute("ClassOpen", nil) -- оставил свой класс
			startSkillClock(player)
			return
		end
	end
	local now = os.clock()
	if now - (lastClassAt[player] or -math.huge) < 0.25 then
		return -- не чаще четырёх раз в секунду: смена класса пересчитывает героя целиком
	end
	lastClassAt[player] = now
	player:SetAttribute("ClassPicked", class) -- выбрал сам: ProfileServer запомнит до следующего захода
	changeClass(player, class)
	startSkillClock(player)
end)

local lastSkillAt = {}
SkillEvent.OnServerEvent:Connect(function(player, action, slot, arg)
	local now = os.clock()
	if now - (lastSkillAt[player] or 0) < 0.15 then
		return
	end
	lastSkillAt[player] = now
	if type(slot) ~= "string" then
		return
	end
	-- Способности и карточки живут только в матче: в лобби, на своей базе и на Арене кнопок нет, а клавиша и геймпад
	-- запрос слали, и щит мага съедал удар босса (отчёт dot 380)
	if player:GetAttribute("MatchSide") == nil then
		return
	end
	-- итог матча решён: развитие героя больше не меняется, поздний запрос отклоняем (отчёт dot 247).
	-- Новых применений поверх празднования тоже нет, а уже начатые догорают (отчёт dot 465).
	if workspace:GetAttribute("MatchOver") then
		return
	end
	if action == "use" then
		-- Ни оглушённый, ни сидящий за пушкой, ни переносимый к алтарю герой умения не применяет
		-- Пока строится поле боя (ArenaWait), тоже: первое нажатие Q закрепило бы вариант за весь будущий матч (отчёт dot, a6b30f3)
		local st = stateOf(player)
		if st.stunUntil > now or player:GetAttribute("ArenaWait") or player:GetAttribute("Gunner") ~= nil or player:GetAttribute("Teleporting") or player:GetAttribute("Held")
			or Heroes.choosing(player) then
			return
		end
		Skills.use(player, slot, arg)
	elseif action == "pick" then
		Skills.pick(player, slot, arg)
		applyItems(player) -- пассивка могла дать прибавку
	elseif action == "card" then
		if Skills.pickCard(player, slot) then
			applyItems(player)
		end
	end
	if player:GetAttribute("ClassOpen") and player:GetAttribute("MatchSide") and player:GetAttribute("Skill_Q") then
		-- первая способность выбрана (или применена без выбора): класс до конца матча
		player:SetAttribute("ClassOpen", nil)
	end
end)

-- Карман героя: золото с кэмпов, ещё не сданное в казну. Хранится атрибутом игрока, его видит интерфейс.
function Heroes.pocket(player)
	return player:GetAttribute("Pocket") or 0
end

function Heroes.addPocket(player, amount)
	if amount ~= 0 then
		player:SetAttribute("Pocket", math.max(0, Heroes.pocket(player) + amount))
		if amount > 0 and Heroes.onPocket then
			pcall(Heroes.onPocket, player, amount)
		end
	end
end

-- Где появляется герой этой стороны: рядом с алтарём, лицом к воротам
-- Перенос героя: сначала просим движок подгрузить мир вокруг новой точки. При подгрузке мира по частям
-- (StreamingIntegrityMode в default.project.json) герой в незагруженном месте стоит замороженным,
-- пока детали не придут, — так игрок и стоял на месте перед началом хода.
-- Переносы приходят не по порядку: пока один ждёт подгрузки мира, может прийти новый.
-- Применяется только последний, и только к тому же персонажу (отчёт тестера 25).
local teleportSeq = setmetatable({}, { __mode = "k" })

-- stillValid (необязательно) — проверка перед самим переносом: за время подгрузки мира он мог устареть
function Heroes.teleport(player, cf, stillValid)
	local character = player.Character
	if not character then
		return
	end
	local seq = (teleportSeq[player] or 0) + 1
	teleportSeq[player] = seq
	OgreFight.letGo(player)
	Skills.stopDrain(player)
	if Heroes.onTeleport then
		Heroes.onTeleport(player) -- сидел за пушкой: сначала встаёт (снимается якорь)
	end
	player:SetAttribute("Teleporting", true) -- пока ждём мир, за пушку не сесть
	pcall(function()
		player:RequestStreamAroundAsync(cf.Position, 5) -- не дольше 5 с, потом переносим всё равно
	end)
	if teleportSeq[player] ~= seq then
		return -- пришёл перенос новее: он и отвечает за позицию
	end
	player:SetAttribute("Teleporting", nil)
	if stillValid and not stillValid() then
		return
	end
	local hum = character:FindFirstChildOfClass("Humanoid")
	if hum and hum.Health <= 0 then
		return -- погиб, пока грузился мир: тело остаётся на месте, новый герой появится сам (отчёт dot 158)
	end
	if character.Parent and player.Character == character then
		OgreFight.letGo(player)
		if Heroes.onTeleport then
			Heroes.onTeleport(player) -- на случай, если якорь успели поставить за время ожидания
		end
		character:PivotTo(cf)
		-- после переноса не долетает прежний прыжок, толчок или рывок (отчёт dot 57)
		local root = rootOf(character)
		if root then
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
		end
		KnockEvent:FireClient(player, { cancel = true }) -- толчок живёт на клиенте: там его и снимаем
	end
end

-- Герой встаёт впереди и сбоку от алтаря: камера в 12 стадах за спиной, и прямо перед алтарём он закрывал героя.
-- slot — место героя на стороне (атрибут MatchSlot): в «2 на 2» напарник встаёт по другую сторону
-- и чуть дальше: там у алтаря стоит знамя игрока (Cosmetics.matchBanners)
local function altarSpawn(side, slot)
	local x, z = altarPosition(side)
	local f = facingOf(side)
	local second = slot == 2
	local px, pz = x + f * (second and 14 or 10), z + (second and 7 or -7)
	local p = Vector3.new(px, groundY(px, pz) + 3.5, pz)
	return CFrame.lookAt(p, p + Vector3.new(f, 0, 0))
end

------------------------------------------------------------------
-- Урон по герою (от существ и от других героев)
------------------------------------------------------------------
local function broadcastHit(attacker, target, position, amount, label, crit)
	HitEvent:FireAllClients({
		attacker = attacker,
		target = target,
		position = position,
		amount = amount,
		label = label, -- "light" / "heavy" / "crit" / "push" / "block" / "dodge"
		crit = crit or nil, -- способность с критом «Удачи»: подпись остаётся "skill"
	})
end

-- source: кто бьёт (Player или модель существа), fromPos: откуда пришёл удар
-- opts: { kind = "light"|"heavy", knock = "none"|"weak"|"medium"|"strong"|"huge", sprint = bool, attackerPlayer = Player?,
--   drag = { velocity, time } — вместо отброса (knock = "none") несёт в эту сторону }
function Heroes.damageHero(victim, amount, source, fromPos, opts)
	opts = opts or {}
	local character = victim.Character
	local hum = aliveHumanoid(character)
	local root = character and rootOf(character)
	if not hum or not root then
		return "none"
	end
	if Heroes.choosing(victim) then
		return "immune" -- идёт заставка или выбор класса: сам он бить не может, значит и его не бьют
	end
	local st = stateOf(victim)
	local now = os.clock()
	if st.invulnUntil > now or Skills.invulnerable(victim) then
		broadcastHit(opts.attackerPlayer, character, root.Position, 0, "dodge")
		return "dodged"
	end
	if not Combat.canHitAgain(st.hitBy[source], now) then
		return "immune"
	end
	st.hitBy[source] = now

	local look = root.CFrame.LookVector
	local toAttacker = fromPos - root.Position
	local frontal = Combat.inFront(look.X, look.Z, toAttacker.X, toAttacker.Z)
	amount *= 1 - (victim:GetAttribute("Armor") or 0) -- броня из лавки гоблина
	local damage, held, stun = Combat.applyBlock(amount, opts.kind or "light", st.blocking, frontal)
	local free = Skills.inForm(victim) -- «Арумагус»: сгусток энергии не оглушить и не сбить с места
	if free then
		stun = 0
	elseif opts.stun and opts.stun > stun then
		stun = opts.stun -- рёв тролля: оглушает и сквозь блок
	end
	if stun > 0 then
		st.blocking = false
		st.stunUntil = now + stun
	end
	damage = Skills.absorb(victim, damage) -- щит мага и облик «Арумагус»
	if damage > 0 then
		if damage >= hum.Health and Skills.preventDeath(victim) then
			damage = math.max(0, hum.Health - 1) -- Неупокоенный: смертельный удар оставляет живым
		end
		hum:TakeDamage(damage)
	end

	local label = held and "block" or (amount > 0 and (opts.label or opts.kind or "light") or "push")
	broadcastHit(opts.attackerPlayer, character, root.Position, damage, label)

	if not free and opts.knock ~= "none" and now >= st.knockImmuneUntil then -- "none" — лужа под ногами: больно, но не толкает
		local side, up = Combat.knockSpeed(opts.knock or "weak", opts.sprint, 0, held)
		local cls = classOf(victim:GetAttribute("HeroClass"))
		if cls and cls.knockMult then
			side *= cls.knockMult -- Повелитель мёртвых тяжёлый
			up *= cls.knockMult
			if cls.E.C.knockMult and victim:GetAttribute("Skill_E") == "C" then
				side *= cls.E.C.knockMult -- Тяжёлая поступь
				up *= cls.E.C.knockMult
			end
		end
		local dir = unitOr(flat(root.Position - fromPos), flat(-look).Magnitude > 0 and flat(-look).Unit or Vector3.xAxis)
		st.knockUntil = now + H.knock.duration + 0.2 -- отброс не считается ни спринтом, ни падением
		KnockEvent:FireClient(victim, {
			velocity = dir * side + Vector3.new(0, up, 0),
			duration = H.knock.duration,
			stun = stun,
		})
		if opts.knock == "strong" or opts.knock == "huge" then
			st.knockImmuneUntil = now + H.knock.immunity
		end
	elseif opts.drag and not free then -- крюк йети: тащит к себе
		st.knockUntil = now + opts.drag.time + 0.2
		KnockEvent:FireClient(victim, { velocity = opts.drag.velocity, duration = opts.drag.time, stun = stun })
	end
	return held and "blocked" or "hit"
end

------------------------------------------------------------------
-- Удары героя
------------------------------------------------------------------
local function sameTeam(a, b)
	if a:GetAttribute("InTrials") and b:GetAttribute("InTrials") then
		return true -- на Арене бойцы друг друга не бьют и не толкают
	end
	local sa, sb = a:GetAttribute("MatchSide"), b:GetAttribute("MatchSide")
	return sa ~= nil and sa == sb
end

-- Дальнобойное оружие класса (посох мага) или nil — меч. На Арене у всех в руке оружие Арены, оно ближнее.
function Heroes.weapon(player)
	if player:GetAttribute("InTrials") then
		return nil
	end
	local c = player:GetAttribute("HeroClass")
	local cls = Config.HeroClasses[c] and c ~= "order" and Config.HeroClasses[c] or Config.HeroClasses[Config.HeroClasses.order[1]]
	local w = cls and cls.weapon
	return w and w.ranged and w or nil
end

-- Не больше n целей, ближние первыми (заряд посоха бьёт ближнюю, а не всех на пути)
function Heroes.nearestFirst(from, targets, n)
	local list = {}
	for _, t in ipairs(targets) do
		if typeof(t) == "Instance" and t:IsA("Model") then
			local r = rootOf(t)
			if t:GetAttribute("Soldier") and soldiers then
				local info = soldiers.get(t)
				r = info and info.root or nil
			end
			if r then
				table.insert(list, { t, (r.Position - from).Magnitude })
			end
		end
	end
	table.sort(list, function(a, b)
		return a[2] < b[2]
	end)
	local out = {}
	for i = 1, math.min(n or 1, #list) do
		out[i] = list[i][1]
	end
	return out
end

AttackEvent.OnServerEvent:Connect(function(player, kind, targets, flags)
	if kind ~= "light" then
		return
	end
	if typeof(targets) ~= "table" or #targets > 8 or not allow("attack", player, 12, 12) then
		return -- поток запросов или слишком много целей (отчёт dot 106)
	end
	-- строгая схема: только массив моделей/частей, без лишних ключей
	local n = 0
	for k, v in pairs(targets) do
		n += 1
		if type(k) ~= "number" or typeof(v) ~= "Instance" then
			return
		end
	end
	if n ~= #targets then
		return
	end
	flags = typeof(flags) == "table" and flags or {}
	-- за пушкой и во время переноса к алтарю не бьют
	if player:GetAttribute("Gunner") ~= nil or player:GetAttribute("Teleporting") or player:GetAttribute("Held") then
		return -- в лапах огра меч не поднять
	end
	local character = player.Character
	local hum = aliveHumanoid(character)
	local root = character and rootOf(character)
	if not hum or not root then
		return
	end
	local st = stateOf(player)
	local now = os.clock()
	if st.stunUntil > now or Heroes.choosing(player) then
		return
	end

	-- Темп: удар не чаще длины взмаха
	if now - st.lastAttack < H.light.time * (player:GetAttribute("AttackSpeed") or 1) * H.latencySlack then
		return
	end
	local combo = Combat.nextCombo(st.combo, now - st.lastAttack)
	st.combo = combo
	local finisher = combo == #H.light.mults -- третий удар серии: сильнее и со свойствами меча, посоха и наруча
	st.lastAttack = now
	st.blocking = false
	-- другие игроки видят взмах: удар серии и номер, чтобы одинаковые подряд тоже сработали (рисует SkillAction)
	st.swings = (st.swings or 0) + 1
	player:SetAttribute("Swing", combo .. ":" .. st.swings)

	-- «Падающий удар» и «удар с разбега» клиент только заявляет, а сервер сверяет со своим
	-- наблюдением за движением героя (Shared.HeroMotion): снижение в воздухе и бег быстрее шага.
	local falling = flags.falling == true and hum.FloorMaterial == Enum.Material.Air and Heroes.fallingNow(player)
	local sprint = flags.sprint == true and Heroes.sprintConfirmed(player)
	local damage, crit = Combat.damage(Heroes.swordHit(player), kind, combo, falling)
	local sword = Levels.sword(player:GetAttribute("HeroLevel") or 1)
	-- Предметы: удар после спринта сильнее (Плащ ветра), третий удар серии толкает дальше (Тяжёлый наруч)
	local knockMult = 1
	for _, it in ipairs(GC.items) do
		if player:GetAttribute("Item_" .. it.id) then
			if it.sprintHit and sprint and not st.sprintHitUsed then
				damage *= it.sprintHit.mult
				st.sprintHitUsed = true
			end
			if it.finisherKnock and finisher then
				knockMult *= it.finisherKnock
			end
		end
	end
	if not sprint then
		st.sprintHitUsed = nil
	end
	local knock = Combat.knockKind(kind, combo)
	local lookX, lookZ = Combat.facing(flags.look, root.CFrame.LookVector.X, root.CFrame.LookVector.Z)
	local look = Vector3.new(lookX, 0, lookZ)

	if Skills.beam(player, root, look) then
		return -- «Арумагус»: вместо посоха луч
	end

	-- Оружие класса: у мага посох бьёт зарядом издалека, у остальных меч вплотную
	local weapon = Heroes.weapon(player)
	local reach = weapon and (weapon.reach + (player:GetAttribute("ReachBonus") or 0)) or H.reach
	-- посох: цели по близости, а лимит считаем по тем, кого заряд реально задел (стена и высота проверяются ниже)
	local hitLimit = math.huge
	if weapon then
		damage *= weapon.mult or 1
		targets = Heroes.nearestFirst(root.Position, targets, 8)
		hitLimit = finisher and weapon.finisherTargets or weapon.targets
	end
	local hitCount = 0
	local struck = false -- взмах уже ранил существо
	local echo = {} -- кого и с какой силой задел посох: их же бьют копии мага
	local boltTo, forks = nil, {} -- куда летит заряд и куда идут его ответвления: остальные задетые посохом

	local seen = {}
	for _, target in ipairs(targets) do
		if typeof(target) == "Instance" and target:IsA("Model") and target ~= character
			and not seen[target] and target:IsDescendantOf(workspace) then
			seen[target] = true
			local troot = rootOf(target)
			if target:GetAttribute("Soldier") and soldiers then
				-- солдат: позиция в бою, а не серверной модели (её двигает клиент)
				local info = soldiers.get(target)
				troot = info and info.root or nil
			end
			if troot then
				local at = troot.Position
				if not weapon then -- кабан в разбеге: игрок бил по тому месту, где видел его
					local was = Creeps.wasAt(target, now, player:GetNetworkPing() + 0.1)
					if was and flat(was - root.Position).Magnitude < flat(at - root.Position).Magnitude then
						at = was
					end
				end
				local offset = flat(at - root.Position)
				-- запас на пинг: мечу 5 стадов, посоху 2 (иначе посох бил на 31 вместо 26, отчёт dot 65)
				local inReach = offset.Magnitude <= reach + (weapon and 2 or H.reachSlack)
				-- в счёт попаданий идут только враги: свой солдат, союзник или скелет не «съедает» заряд
				local mySide = player:GetAttribute("MatchSide")
				local victimPlayer = Players:GetPlayerFromCharacter(target)
				local enemy = Creeps.isCreep(target)
					or (target:GetAttribute("Soldier") and soldiers ~= nil and mySide ~= nil and target:GetAttribute("Side") ~= mySide)
					or (victimPlayer ~= nil and not sameTeam(player, victimPlayer))
				-- заряд летит туда, куда смотрит маг (конус ±60°), меч задевает и вбок
				local ahead = offset.Magnitude < 2 or look:Dot(offset.Unit) > (weapon and 0.5 or -0.2)
				-- не по тем, кто сильно выше или ниже (на стене, под мостом), и не сквозь стену или ворота
				local level = math.abs(at.Y - root.Position.Y) <= (H.reachHeight or 8)
				local hitAt = nil
				if enemy and inReach and ahead and level and hitCount < hitLimit then
					if weapon then
						hitAt = Sight.shotAt(root.Position, troot.Position, { character, target }, mySide)
					elseif Sight.clear(root.Position, at, { character, target }, mySide) then
						hitAt = at
					end
				end
				if hitAt then
					hitCount += 1
					local dir = unitOr(offset, look)
					if not boltTo then
						boltTo = hitAt -- заряд у наблюдателей летит в первую цель
					elseif weapon then
						table.insert(forks, hitAt)
					end
					if Creeps.isCreep(target) then
						local amount, lucky = Skills.modifyOutgoing(player, target, damage, root.Position)
						local dealt, note = Creeps.damage(target, amount, player, dir, knock, sprint, { knockMult = knockMult })
						if dealt > 0 then
							-- показываем, сколько прошло на самом деле: каменная кожа голема режет, раскрытый получает вдвое или втрое
							broadcastHit(player, target, troot.Position, math.floor(dealt + 0.5), note or ((crit or lucky) and "crit" or kind))
							Skills.afterSwordHit(player, target, dealt, not struck)
							struck = true
							table.insert(echo, { model = target, amount = amount })
							if sword.lifesteal then
								Heroes.heal(player, dealt * sword.lifesteal) -- рунный меч
							end
						end
					elseif target:GetAttribute("Soldier") and soldiers then
						-- вражеский солдат на линии: меч бьёт вполсилы, третий удар серии отталкивает группу
						local mySide = player:GetAttribute("MatchSide")
						if mySide and target:GetAttribute("Side") ~= mySide then
							local amount = damage * Config.HeroLevels.soldierMult * Skills.firstHit(player, target)
							local dealt = soldiers.damage(target, amount, player, dir, finisher)
							if dealt > 0 then
								broadcastHit(player, target, troot.Position, math.floor(dealt + 0.5), crit and "crit" or kind)
								table.insert(echo, { model = target, amount = damage })
							end
						end
					else
						local victim = Players:GetPlayerFromCharacter(target)
						if victim and not sameTeam(player, victim) then
							Heroes.damageHero(victim, H.pvpDamage and damage or 0, player, root.Position, {
								kind = kind,
								knock = knock,
								sprint = sprint,
								attackerPlayer = player,
								label = crit and "crit" or kind,
							})
						end
					end
				end
			end
		end
	end

	if weapon then
		-- Один летящий заряд на выстрел, как у самого стрелка (он рисует свой сразу при нажатии):
		-- в первую цель, к остальным задетым от него отходят тонкие нити (forks), а при промахе — на всю дальность посоха
		local to = boltTo
		if not to then
			-- промах: заряд гаснет о стену тем же лучом, что у стрелка (Shared.Sight, отчёт dot 95)
			to = Sight.shotEnd(root.Position, root.Position + look * reach, { character }, player:GetAttribute("MatchSide"))
		end
		for _, other in ipairs(Players:GetPlayers()) do
			if other ~= player then
				StaffEvent:FireClient(other, player, root.Position, to, finisher, forks)
			end
		end
		Skills.echoStrike(player, echo, finisher)
	end

	-- Особые свойства мечей: стальной рубит всех рядом третьим ударом, легендарный пускает им же волну
	local extra = nil
	if sword.cleave and finisher then
		extra = {}
		for _, m in ipairs(Creeps.inRadius(root.Position, sword.cleave.radius)) do
			local c = Creeps.get(m)
			local d = flat(c.root.Position - root.Position)
			if not seen[m] and (d.Magnitude < 2 or look:Dot(d.Unit) > -0.2)
				and math.abs(c.root.Position.Y - root.Position.Y) <= H.reachHeight
				and Sight.clear(root.Position, c.root.Position, { character, m }, player:GetAttribute("MatchSide")) then
				table.insert(extra, { m, sword.cleave.mult })
			end
		end
	elseif sword.wave and finisher then
		extra = {}
		for _, m in ipairs(Creeps.inRadius(root.Position + look * (sword.wave.length / 2), sword.wave.length / 2 + sword.wave.width)) do
			local c = Creeps.get(m)
			local d = flat(c.root.Position - root.Position)
			local along = d:Dot(look)
			if not seen[m] and along > 0 and along <= sword.wave.length + 1 and (d - look * along).Magnitude <= sword.wave.width
				and math.abs(c.root.Position.Y - root.Position.Y) <= H.reachHeight
				and Sight.clear(root.Position, c.root.Position, { character, m }, player:GetAttribute("MatchSide")) then
				table.insert(extra, { m, sword.wave.mult })
			end
		end
	end
	for _, e in ipairs(extra or {}) do
		local m, mult = e[1], e[2]
		local c = Creeps.get(m)
		if c then
			local amount, lucky = Skills.modifyOutgoing(player, m, damage * mult, root.Position)
			local d = flat(c.root.Position - root.Position)
			local dealt, note = Creeps.damage(m, amount, player, unitOr(d, look), "weak", false, { skill = true })
			if dealt > 0 then
				broadcastHit(player, m, c.root.Position, math.floor(dealt + 0.5), note or "skill", lucky)
			end
		end
	end
end)

local ACTIONS = { potion = true }
ActionEvent.OnServerEvent:Connect(function(player, action)
	if action == "breakFree" then -- частые нажатия в лапах огра: свой счёт, мелкие дребезги отсеет OgreRules.tap
		if allow("breakFree", player, 16, 16) then
			OgreFight.tap(player)
		end
		return
	end
	if not ACTIONS[action] or not allow("action", player, 10, 10) then
		return -- неизвестное действие или поток запросов
	end
	Heroes.drinkPotion(player)
end)

------------------------------------------------------------------
-- Появление, смерть и возрождение
------------------------------------------------------------------
Players.RespawnTime = 60 -- запасной вариант; обычно возрождает этот модуль сам, раньше
-- [Player] = номер смерти, пока герой мёртв и ждёт возрождения. Номер нужен, чтобы таймер прошлой смерти
-- не возродил героя раньше срока после досрочного возрождения и новой гибели (отчёт dot 103)
local pendingRespawn = {}
local deathCount = {}

local function currentTurn()
	return workspace:GetAttribute("BattleTurn")
end

-- death — номер смерти, к которой относится таймер; без него (новый ход) возрождает любую ожидающую
local function respawn(player, death)
	local pending = pendingRespawn[player]
	if pending and player.Parent and (death == nil or death == pending) then
		pendingRespawn[player] = nil
		player:LoadCharacter()
	end
end

local function onCharacter(player, character)
	-- аватар может грузиться дольше 10 с: ждём ещё, пока персонаж тот же, иначе он остался бы без меча,
	-- здоровья и возрождения (отчёт dot 138)
	local hum = nil
	for _ = 1, 12 do
		hum = character:WaitForChild("Humanoid", 10)
		if hum or player.Character ~= character then
			break
		end
	end
	if not hum then
		return
	end
	local maxHp = heroMaxHp(player)
	hum.MaxHealth = maxHp
	hum.Health = maxHp
	giveSword(character)
	-- Рука сменилась (пересборка тела аватара): переварить меч к новой руке
	character.ChildAdded:Connect(function(child)
		if child.Name == "RightHand" or child.Name == "Right Arm" then
			task.defer(giveSword, character)
		end
	end)
	state[player] = nil -- новая жизнь, чистое состояние

	local side = player:GetAttribute("MatchSide")
	if side and currentTurn() then
		local root = character:WaitForChild("HumanoidRootPart", 10)
		if root then
			task.defer(function()
				if character.Parent then
					Heroes.teleport(player, altarSpawn(side, player:GetAttribute("MatchSlot")), function()
						return player:GetAttribute("MatchSide") == side -- матч мог кончиться, пока грузился мир
					end)
				end
			end)
		end
	end

	hum.Died:Connect(function()
		if Heroes.onHeroDied then
			task.spawn(Heroes.onHeroDied, player)
		end
		state[player] = nil
		player:SetAttribute("Depositing", nil)
		local root = rootOf(character)
		if root then
			Heroes.dropPocket(player, root.Position)
		end
		local death = (deathCount[player] or 0) + 1
		deathCount[player] = death
		pendingRespawn[player] = death
		local delay = Combat.respawnDelay(player:GetAttribute("MatchSide") and currentTurn() or nil)
		task.delay(delay, respawn, player, death)
	end)
end

local function onPlayer(player)
	if not player:GetAttribute("HeroClass") then
		player:SetAttribute("HeroClass", Config.HeroClasses.order[1]) -- пока не выбрал — маг
	end
	applyClass(player)
	-- матч кончился или игрок из него вышел: щит, облик Арумагуса, копии, скелеты и карточки остаются в нём
	player:GetAttributeChangedSignal("MatchSide"):Connect(function()
		if player:GetAttribute("MatchSide") == nil then
			player:SetAttribute("Wish", nil)
			player:SetAttribute("Stash", nil)
			Skills.reset(player)
			applyItems(player)
		end
	end)
	player:GetAttributeChangedSignal("HeroClass"):Connect(function()
		player:SetAttribute("Wish", nil) -- у другого класса другие вещи
		player:SetAttribute("Stash", nil)
	end)
	player.CharacterAdded:Connect(function(character)
		onCharacter(player, character)
	end)
	if player.Character then
		task.spawn(onCharacter, player, player.Character)
	end
end

Players.PlayerAdded:Connect(onPlayer)
for _, p in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayer, p)
end
Players.PlayerRemoving:Connect(function(player)
	lastBuyAt[player] = nil
	lastSkillAt[player] = nil
	lastClassAt[player] = nil
	for _, list in pairs(buckets) do
		list[player] = nil
	end
	state[player] = nil
	pendingRespawn[player] = nil
	deathCount[player] = nil
end)

-- Новый ход: алтари на месте (замки могли перестроиться), а кто мёртв, возрождается сразу,
-- если ход наступил раньше конца отсчёта
workspace:GetAttributeChangedSignal("BattleTurn"):Connect(function()
	if not currentTurn() then
		return
	end
	buildAltar(1)
	buildAltar(2)
	Creeps.onTurn(currentTurn())
	for player in pairs(pendingRespawn) do
		if player:GetAttribute("MatchSide") then
			task.spawn(respawn, player)
		end
	end
end)

------------------------------------------------------------------
-- Сдача золота в казну и выпавшее золото
------------------------------------------------------------------
-- Золото уходит в казну само, пока живой герой внутри стен своего замка (решение ilias 27.12.2026: кнопки «В казну»
-- нет, у сундука стоять не нужно). Уходит постепенно, Config.Army.depositRate в секунду: видно, как летят монеты.
-- Атрибут Depositing = "near", пока карман тает: по нему клиент показывает полёт, счётчик и открытый сундук.
local function bankGold(player, st, side, home, step)
	local pocket = home and Heroes.onDeposit and not workspace:GetAttribute("MatchOver") and Heroes.pocket(player) or 0
	if pocket <= 0 then
		st.depositAcc = 0
		if player:GetAttribute("Depositing") then
			player:SetAttribute("Depositing", nil)
		end
		return
	end
	player:SetAttribute("Depositing", "near")
	st.depositAcc = (st.depositAcc or 0) + AC.depositRate * step
	local amount = math.min(pocket, math.floor(st.depositAcc))
	if amount > 0 then
		st.depositAcc -= amount
		Heroes.addPocket(player, -amount)
		Heroes.onDeposit(player, side, amount)
	end
end

local swordCheck = 0
local drops = {} -- { part, amount, expires }
local dropFolder = Instance.new("Folder")
dropFolder.Name = "GoldDrops"
dropFolder.Parent = workspace

-- Смерть: доля золота из кармана падает на землю (куски реликвии остаются у героя).
-- Лежат минуту, подобрать может любой герой.
function Heroes.dropPocket(player, position)
	local gold = math.floor(Heroes.pocket(player) * AC.deathDrop)
	-- куски реликвии при смерти остаются у героя (решение ilias 21.12: «исправить потерю реликвий после смерти»)
	local shards = 0
	if gold <= 0 then
		return
	end
	Heroes.addPocket(player, -gold)
	local y = Sight.floorY(position) or groundY(position.X, position.Z) -- погиб под крышей или мостом: золото лежит там же, а не наверху
	local pile = Instance.new("Part")
	pile.Name = "Loot"
	pile.Anchored = true
	pile.CanCollide = false
	pile.Shape = Enum.PartType.Cylinder
	pile.Size = Vector3.new(0.8, 3, 3)
	pile.CFrame = CFrame.new(position.X, y + 0.4, position.Z) * CFrame.Angles(0, 0, math.rad(90))
	pile.Material = Enum.Material.Neon
	pile.Color = gold > 0 and Color3.fromRGB(240, 196, 70) or Color3.fromRGB(190, 140, 255)
	pile.Parent = dropFolder
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(140, 24)
	gui.StudsOffset = Vector3.new(0, 2.5, 0)
	gui.MaxDistance = 60
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	local parts = {}
	if gold > 0 then
		table.insert(parts, gold .. " з.")
	end
	if shards > 0 then
		table.insert(parts, shards .. " реликв.")
	end
	text.Text = table.concat(parts, " + ")
	text.TextColor3 = pile.Color
	text.TextStrokeTransparency = 0.3
	text.Font = Enum.Font.GothamBold
	text.TextScaled = true
	text.Parent = gui
	gui.Parent = pile
	table.insert(drops, { part = pile, amount = gold, shards = shards, expires = os.clock() + AC.dropLifetime })
end

-- Обнулить карман, опыт, умения и предметы одного героя
local function resetHero(p)
	p:SetAttribute("Pocket", 0)
	p:SetAttribute("Depositing", nil)
	p:SetAttribute("Shards", 0)
	p:SetAttribute("XP", 0)
	p:SetAttribute("HeroLevel", 1)
	Skills.reset(p, true) -- первая способность, взятая в этом матче, остаётся
	p:SetAttribute("SkillPickUntil", nil)
	p:SetAttribute("ClassOpen", nil) -- окно класса открывает только фаза выбора (Heroes.openClassPick)
	p:SetAttribute("Upgrades", nil)
	p:SetAttribute("Cards", nil)
	p:SetAttribute("Potions", 0)
	p:SetAttribute("Wish", nil)
	p:SetAttribute("Stash", nil)
	for _, it in ipairs(GC.items) do
		p:SetAttribute("Item_" .. it.id, nil)
	end
	applyItems(p)
	-- раны и память об ударах прошлого матча в новый не переходят (отчёт dot 241)
	stateOf(p).hitBy = {}
	local hum = aliveHumanoid(p.Character)
	if hum then
		hum.Health = hum.MaxHealth
	end
end

-- Фаза выбора класса в начале матча (BattleServer, до первой волны). Окно выбора сначала спрашивает
-- класс (оставить или сменить), потом первую способность. Фаза кончается, когда все выбрали или вышло время:
-- тогда класс закрывается, а кто не выбрал способность, получает первый вариант.
function Heroes.openClassPick(players)
	for _, p in ipairs(players) do
		if p.Parent == Players then
			p:SetAttribute("ClassOpen", true)
		end
	end
end

-- Идёт заставка или фаза выбора, и игрок в матче: пока все смотрят и выбирают, никто не бьёт и не колдует (отчёт dot 78),
-- иначе один выбирает, а другой уже фармит
function Heroes.choosing(player)
	return (workspace:GetAttribute("ClassPickUntil") ~= nil or workspace:GetAttribute("MatchIntro") ~= nil)
		and player:GetAttribute("MatchSide") ~= nil
end

-- Кто ещё выбирает: класс открыт или первая способность не выбрана. Вышедший из матча
-- (остался на сервере, но без MatchSide) остальных не задерживает.
function Heroes.classPickPending(players)
	for _, p in ipairs(players) do
		if p.Parent == Players and p:GetAttribute("MatchSide") ~= nil
			and (p:GetAttribute("ClassOpen") or not p:GetAttribute("Skill_Q")) then
			return true
		end
	end
	return false
end

function Heroes.closeClassPick(players, autoPick)
	for _, p in ipairs(players) do
		if p.Parent == Players then
			p:SetAttribute("ClassOpen", nil)
			-- вышедшему в лобби способность не назначаем: выберет сам в следующем матче (отчёт dot 88)
			if autoPick and p:GetAttribute("MatchSide") ~= nil and not p:GetAttribute("Skill_Q") then
				-- бой уже идёт, а у него ещё есть время. Полсекунды сверху: клиент сам шлёт отмеченную способность к концу срока
				startSkillClock(p)
				local until_, match = p:GetAttribute("SkillPickUntil"), p:GetAttribute("MatchId")
				task.delay(math.max(0, until_ - workspace:GetServerTimeNow()) + 0.5, function()
					if p.Parent == Players and p:GetAttribute("SkillPickUntil") == until_ and p:GetAttribute("MatchId") == match
						and p:GetAttribute("MatchSide") ~= nil and not p:GetAttribute("Skill_Q") then
						Skills.pick(p, "Q", "A") -- не успел — первый вариант своего класса
						applyItems(p)
					end
				end)
			end
		end
	end
end

-- Убрать всё выпавшее золото и обнулить карманы (начало и конец матча).
-- players — участники матча: героев в лобби это не касается, и ошибка у одного игрока
-- не срывает старт матча (отчёт тестера 28). Без списка — все игроки на сервере.
-- keepDrops: сбросить только этих героев (опоздавший в идущий бой), лут на карте не трогать
function Heroes.resetGold(players, keepDrops)
	if not keepDrops then
		for _, d in ipairs(drops) do
			d.part:Destroy()
		end
		drops = {}
	end
	for _, p in ipairs(players or Players:GetPlayers()) do
		if p.Parent == Players then
			local ok, err = pcall(resetHero, p)
			if not ok then
				warn("Сброс героя " .. p.Name .. " не удался: " .. tostring(err))
			end
		end
	end
end

-- Герой этой стороны встаёт у алтаря (начало матча)
function Heroes.sendToAltar(player)
	local side = player:GetAttribute("MatchSide")
	local character = player.Character
	if side and character and aliveHumanoid(character) then
		-- без ожидания: двух игроков переносим сразу. Перенос отменяется, если пока грузился мир
		-- передышка кончилась (началась волна) или игрок вышел из матча (отчёт dot 80)
		local turn = workspace:GetAttribute("BattleTurn")
		local locked = workspace:GetAttribute("GatesLocked")
		task.spawn(Heroes.teleport, player, altarSpawn(side, player:GetAttribute("MatchSlot")), function()
			return workspace:GetAttribute("BattleTurn") == turn and workspace:GetAttribute("GatesLocked") == locked
				and player:GetAttribute("MatchSide") == side
		end)
	end
end

-- Кэмп зачищен: золото делится по доле урона, куски реликвии поровну между всеми, кто бил кэмп.
local function onCampCleared(camp)
	local damage = {}
	for p, d in pairs(camp.damageBy) do
		if typeof(p) == "Instance" and p.Parent and d > 0 then
			table.insert(damage, { who = p, dealt = d })
		end
	end
	camp.damageBy = {}
	if #damage == 0 then
		return
	end
	table.sort(damage, function(a, b)
		return a.dealt > b.dealt
	end)
	-- герой-бот бил этот же кэмп: его доля золота идёт ему (BotHero), игрокам — остальное
	local gold = Rewards.byDamage(camp.goldSplit and camp.goldSplit.people or camp.gold or 0, damage)
	local shards = Rewards.even(camp.shards or 0, #damage)
	if Heroes.onCampCleared then
		local who = {}
		for _, d in ipairs(damage) do
			if d.who:IsA("Player") then
				table.insert(who, d.who)
			end
		end
		pcall(Heroes.onCampCleared, who)
	end
	for i, d in ipairs(damage) do
		local p = d.who
		local g, sh = gold[i].got, shards[i]
		if g > 0 then
			Heroes.addPocket(p, g)
		end
		if sh > 0 then
			p:SetAttribute("Shards", (p:GetAttribute("Shards") or 0) + sh)
		end
		local root = p.Character and rootOf(p.Character)
		if root and (g > 0 or sh > 0) then
			HitEvent:FireClient(p, { position = root.Position + Vector3.new(0, 3, 0), gold = g, shards = sh })
		end
	end
end

-- Моб убит: его опыт поровну между всеми, кто его бил. Опыт поднимает уровень героя.
local function onCreepKilled(hurtBy, xp, position, killer, model)
	Skills.onCreepKilled(killer, model, position)
	local list = {}
	for p in pairs(hurtBy) do
		if typeof(p) == "Instance" and p.Parent then
			table.insert(list, p)
		end
	end
	if #list == 0 then
		return
	end
	local each = math.floor(xp / #list + 0.5)
	for _, p in ipairs(list) do
		Heroes.addXp(p, each)
		HitEvent:FireClient(p, { position = position + Vector3.new(0, 3, 0), xp = each })
	end
end

------------------------------------------------------------------
-- Движение героя глазами сервера: спринт и падение (правила в Shared.HeroMotion)
------------------------------------------------------------------
local function walkSpeedOf(player, hum)
	local haste = 1
	if workspace:GetServerTimeNow() < (player:GetAttribute("HasteUntil") or 0) then
		haste = player:GetAttribute("HasteMult") or 1
	end
	return hum.WalkSpeed * (player:GetAttribute("SpeedMult") or 1) * haste
end

local function trackMotion(player, st, step, now)
	local character = player.Character
	local hum = aliveHumanoid(character)
	local root = character and rootOf(character)
	if not st.motion or st.motionOf ~= character then
		st.motion = Motion.newTrack(player:GetAttribute("StaminaMult"))
		st.motionOf = character
	end
	if not hum or not root then
		st.motion.x = nil
		return
	end
	local pos = root.Position
	Motion.track(st.motion, {
		now = now,
		dt = step,
		x = pos.X,
		y = pos.Y,
		z = pos.Z,
		walk = walkSpeedOf(player, hum),
		staminaMult = player:GetAttribute("StaminaMult"),
		knocked = now < (st.knockUntil or 0),
		inAir = hum.FloorMaterial == Enum.Material.Air,
	})
	if not Motion.sprintConfirmed(st.motion) then
		st.sprintHitUsed = nil -- разбег кончился: следующий снова усилит удар (Плащ ветра, отчёт dot 375)
	end
end

function Heroes.sprintConfirmed(player)
	return Motion.sprintConfirmed(stateOf(player).motion)
end

function Heroes.fallingNow(player)
	local st = stateOf(player)
	local root = player.Character and rootOf(player.Character)
	local now = os.clock()
	return root ~= nil and now >= (st.knockUntil or 0) and Motion.falling(st.motion, root.Position.Y, now)
end

local motionAcc = 0
RunService.Heartbeat:Connect(function(dt)
	motionAcc += dt
	if motionAcc < HeroMotion.Tuning.step then
		return
	end
	local step = motionAcc
	motionAcc = 0
	local now = os.clock()
	for _, player in ipairs(Players:GetPlayers()) do
		if player.Character then
			trackMotion(player, stateOf(player), step, now)
		end
	end
end)

local acc = 0
RunService.Heartbeat:Connect(function(dt)
	acc += dt
	if acc < 0.1 then
		return
	end
	local step = acc
	acc = 0
	local now = os.clock()
	-- Раз в секунду: меч на месте и приварен к живой руке (страховка к ChildAdded)
	swordCheck = (swordCheck or 0) + step
	if swordCheck >= 1 then
		swordCheck = 0
		for _, p in ipairs(Players:GetPlayers()) do
			local character = p.Character
			if character and aliveHumanoid(character) then
				giveSword(character)
			end
		end
	end
	-- На своей базе (внутри стен своего замка) герой лечится: возврат домой — осмысленный отдых
	for _, p in ipairs(Players:GetPlayers()) do
		local side = p:GetAttribute("MatchSide")
		local character = p.Character
		local hum = aliveHumanoid(character)
		local root = character and rootOf(character)
		local home = false
		if side and hum and root then
			local ax = altarPosition(side)
			local pos = root.Position
			home = Geo.inCastle(pos.X, pos.Z) and (pos.X < 0) == (ax < 0)
			if home and hum.Health < hum.MaxHealth then
				hum.Health = math.min(hum.MaxHealth, hum.Health + hum.MaxHealth * H.baseRegen * step)
			end
			-- передышка: ворота закрыты, с базы не выйти (и через пролом павших ворот тоже) — возвращаем к алтарю
			if not home and workspace:GetAttribute("GatesLocked") and not p:GetAttribute("Teleporting") then
				local st = stateOf(p)
				if now - (st.lockedBackAt or 0) > 1 then
					st.lockedBackAt = now
					Heroes.notify(p, "Передышка: ворота закрыты до начала хода")
					-- место по слоту (напарник в 2 на 2 встаёт рядом); перенос отменяется, если пока
					-- подгружался мир, передышка кончилась или матч сменился (отчёт dot 65)
					local turn = workspace:GetAttribute("BattleTurn")
					task.spawn(Heroes.teleport, p, altarSpawn(side, p:GetAttribute("MatchSlot")), function()
						return workspace:GetAttribute("GatesLocked") == true and workspace:GetAttribute("BattleTurn") == turn
							and p:GetAttribute("MatchSide") == side
					end)
				end
			end
		end
		if (p:GetAttribute("AtBase") == true) ~= home then
			p:SetAttribute("AtBase", home or nil)
		end
		if side and hum and root then
			local st = stateOf(p)
			bankGold(p, st, side, home, step)
			if home and p:GetAttribute("Stash") and not workspace:GetAttribute("MatchOver") then
				takeStash(p)
			end
		elseif p:GetAttribute("Depositing") then
			p:SetAttribute("Depositing", nil)
		end
		if side and p:GetAttribute("Wish") then
			serveWish(p)
		end
	end
	-- Выпавшее золото: подбирает любой живой герой рядом, через минуту оно исчезает
	for i = #drops, 1, -1 do
		local d = drops[i]
		local taken = false
		if now >= d.expires then
			taken = true
		else
			for _, p in ipairs(Players:GetPlayers()) do
				local character = p.Character
				local root = character and rootOf(character)
				if root and aliveHumanoid(character)
					and (flat(root.Position - d.part.Position)).Magnitude <= AC.pickupRadius then
					Heroes.addPocket(p, d.amount)
					if d.shards > 0 then
						p:SetAttribute("Shards", (p:GetAttribute("Shards") or 0) + d.shards)
					end
					HitEvent:FireClient(p, { position = d.part.Position + Vector3.new(0, 2, 0), gold = d.amount, shards = d.shards, pickup = true }) -- pickup: звук подбора (клиент Audio)
					taken = true
					break
				end
			end
		end
		if taken then
			d.part:Destroy()
			table.remove(drops, i)
		end
	end
end)

Creeps.init({
	damageHero = Heroes.damageHero,
	broadcastHit = broadcastHit,
	onCampCleared = onCampCleared,
	onCreepKilled = onCreepKilled,
	missChance = Skills.missChance,
})
Creeps.spawnTrainingCamps() -- кэмпы стоят и вне матча, чтобы было на ком тренироваться
Skills.init({
	broadcastHit = broadcastHit,
	notify = function(player, position, text)
		HitEvent:FireClient(player, { position = position, note = text })
	end,
	stopPush = function(player)
		KnockEvent:FireClient(player, { cancel = true })
	end,
	swordHit = Heroes.swordHit,
	heal = Heroes.heal,
	bolt = function(from, to, big, forks, owner) -- заряд посоха без хозяина: копия мага, его видят все
		StaffEvent:FireAllClients(nil, from, to, big, forks, owner)
	end,
})

return Heroes
