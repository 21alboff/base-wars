-- ModuleScript "Hypogeum" -> ServerScriptService.Server.Trials
-- Подземелье под ареной, одно на сервер: главная комната с местами бойцов, лавка огра и галерея, которая дугой
-- обходит арену. Всего четырнадцать арок, за каждой каменная комната: платформа, а за решёткой спит босс.
-- Числа и схема — Shared.ArenaMap. Уровни, доступ и лучшее время над арками у каждого игрока свои: их пишет клиент (ArenaHub).

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Map = require(Shared:WaitForChild("ArenaMap"))
local Rules = require(Shared:WaitForChild("TrialRules"))
local Races = require(Shared:WaitForChild("Races"))
local Build = require(script.Parent.Build)
local ArenaHD = require(script.Parent.ArenaHD)

local Hypogeum = {}

local C, M = Build.C, Enum.Material
local part, trim, round, ball = Build.part, Build.trim, Build.round, Build.ball
local rgb, v3 = Color3.fromRGB, Vector3.new
local TOP = Map.CEILING

------------------------------------------------------------------
-- Место бойца: манекен-гладиатор, за ним стойка с оружием
------------------------------------------------------------------
local FREE = rgb(150, 116, 76) -- туника на свободном месте

-- cf — точка на полу, манекен смотрит по −Z рамки, на своего бойца. Humanoid нужен, чтобы удар героя его «видел».
local function buildDummy(parent, cf)
	local model = Instance.new("Model")
	model.Name = "Манекен бойца"
	part(model, "Base", v3(3.6, 0.6, 3.6), cf * CFrame.new(0, 0.3, 0), C.darkWood, M.Wood)
	trim(model, "Post", v3(0.8, 3.6, 0.8), cf * CFrame.new(0, 2.2, 0), C.wood, M.Wood)
	local body = part(model, "HumanoidRootPart", v3(2.4, 2.9, 1.5), cf * CFrame.new(0, 4.9, 0), rgb(205, 178, 108), M.Fabric)
	trim(model, "Tunic", v3(2.7, 1.5, 1.8), cf * CFrame.new(0, 3.3, 0), FREE, M.Fabric)
	trim(model, "Chest", v3(2.6, 1.7, 1.8), cf * CFrame.new(0, 5.4, 0), C.bronze, M.Metal)
	trim(model, "Belt", v3(2.65, 0.45, 1.85), cf * CFrame.new(0, 4.25, 0), C.darkWood, M.Leather)
	trim(model, "Arms", v3(5, 0.6, 0.6), cf * CFrame.new(0, 5.9, 0), C.wood, M.Wood)
	trim(model, "Head", v3(1.4, 1.5, 1.4), cf * CFrame.new(0, 7.2, 0), rgb(196, 166, 114), M.Fabric)
	trim(model, "Helmet", v3(1.7, 0.9, 1.7), cf * CFrame.new(0, 7.8, 0), C.bronze, M.Metal)
	trim(model, "Visor", v3(1.3, 0.35, 0.2), cf * CFrame.new(0, 7.35, -0.8), C.bronze, M.Metal)
	trim(model, "Crest", v3(0.35, 0.9, 2.1), cf * CFrame.new(0, 8.6, 0.1), C.red, M.Fabric)
	local shield = round(model, "Shield", 2.8, 0.35, cf * CFrame.new(2.4, 5.2, -0.7) * CFrame.Angles(math.rad(90), 0, 0), C.red, M.Wood)
	shield.Name = "Shield"
	ball(model, "Boss", 0.9, cf * CFrame.new(2.4, 5.2, -0.9), C.gold, M.Metal)
	trim(model, "Sword", v3(0.35, 3.2, 0.15), cf * CFrame.new(-2.4, 6.9, -0.3) * CFrame.Angles(math.rad(-20), 0, 0), C.wood, M.Wood)
	local hum = Instance.new("Humanoid")
	hum.MaxHealth, hum.Health = 1000, 1000
	hum.DisplayName = "Манекен бойца"
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None -- имя бойца написано на стойке
	hum.RequiresNeck = false
	hum.BreakJointsOnDeath = false
	hum.Parent = model
	model.PrimaryPart = body
	model:SetAttribute("TrialDummy", true)
	model.Parent = parent
	return model
end

local function buildSpot(parent, cf)
	local model = Instance.new("Model")
	model.Name = "Spot"
	model.Parent = parent
	trim(model, "Mat", v3(10, 0.1, 13), cf * CFrame.new(0, 0.05, -9.5), C.sand, M.Sand)
	-- стойка у стены: доска, полки, столбы; оружие кладёт dressSpot
	part(model, "RackBoard", v3(9, 8.4, 0.5), cf * CFrame.new(0, 4.2, -0.4), C.darkWood, M.WoodPlanks)
	for _, y in ipairs({ 1.1, 4.7 }) do
		trim(model, "RackShelf", v3(9.4, 0.4, 1.4), cf * CFrame.new(0, y, -1), C.wood, M.Wood)
	end
	for _, x in ipairs({ -4.8, 4.8 }) do
		part(model, "RackPost", v3(0.8, 9.4, 1.2), cf * CFrame.new(x, 4.7, -0.7), C.wood, M.Wood)
	end
	-- табличка висит на цепях перед столбами, чтобы её было видно сбоку
	local plate = trim(model, "Plate", v3(8.4, 2.2, 0.3), cf * CFrame.new(0, 12.9, -3.7), C.darkWood, M.Wood)
	trim(model, "PlateRim", v3(8.8, 2.6, 0.2), cf * CFrame.new(0, 12.9, -3.55), C.bronze, M.Metal)
	for _, x in ipairs({ -2.9, 2.9 }) do
		trim(model, "PlateChain", v3(0.2, 4, 0.2), cf * CFrame.new(x, 15.9, -3.6), C.iron, M.Metal)
	end
	local text = Build.sign(plate, Enum.NormalId.Front, "", 44)
	-- выбор вида оружия: кнопку включает у себя только хозяин места (ArenaGuide)
	local choose = Build.prompt(model.RackBoard, "Выбрать вид оружия", "Оружейная стойка")
	choose.Name, choose.Enabled, choose.MaxActivationDistance = "WeaponRack", false, 7
	local ground = cf * CFrame.new(0, 0, -Map.DUMMY_AT)
	local dummy = buildDummy(model, ground)
	local rack = Instance.new("Model")
	rack.Name = "Rack"
	rack.Parent = model
	return {
		model = model, cf = cf, text = text, rack = rack, dummy = dummy, ground = ground, pivot = dummy:GetPivot(),
		stand = cf * CFrame.new(0, 3.5, -Map.STAND_AT) * CFrame.Angles(0, math.pi, 0), -- боец лицом к манекену и стойке
	}
end

-- Кому принадлежит место: имя, оружие и раса бойца. owner = nil — место свободно.
-- owner: { id, name, race, weapon, line, mult } — line: строка о прокачке, mult: во сколько раз лучше обычного манекен
function Hypogeum.dressSpot(spot, owner)
	spot.text.Text = owner and string.format("%s%s\n%s", owner.name, (owner.mult or 1) > 1 and " · Манекен ×" .. owner.mult or "", owner.line) or "Место бойца"
	spot.text.TextColor3 = owner and rgb(255, 226, 160) or rgb(170, 150, 120)
	local race = owner and Races.List[owner.race]
	local color = race and rgb(race.color[1], race.color[2], race.color[3])
	spot.owner = owner
	spot.model:SetAttribute("Owner", owner and owner.id or nil)
	for _, name in ipairs({ "Tunic", "Shield", "Crest" }) do
		local p = spot.dummy:FindFirstChild(name)
		if p then
			p.Color = color or name == "Tunic" and FREE or C.red
		end
	end
	if spot.hd then
		ArenaHD.tint(spot, color or FREE)
	end
	local level = owner and owner.weapon or 0
	if spot.level == level then
		return
	end
	spot.level = level
	spot.rack:ClearAllChildren()
	if not owner then
		return
	end
	if spot.hd then
		ArenaHD.rack(spot, level)
		return
	end
	-- десять видов оружия по порядку: своё блестит, до остального ещё расти
	for i in ipairs(Rules.Weapons) do
		local col, row = (i - 1) % 5, i <= 5 and 0 or 1
		Build.weapon(spot.rack, spot.cf * CFrame.new((col - 2) * 1.8, row == 0 and 5.1 or 1.4, -1.3) * CFrame.Angles(math.rad(5), 0, 0), i, i <= level)
	end
end

------------------------------------------------------------------
-- Комната уровня
------------------------------------------------------------------
local TAN = math.tan(math.rad(Map.CELL_STEP / 2))

local function buildCell(parent, at, hall)
	local STEP = Map.cellStep(hall)
	local TAN, k = math.tan(math.rad(STEP / 2)), hall == 1 and 1 or Map.SQUEEZE
	local function polar(r, y, x)
		return at * Map.at(hall, r) * CFrame.new(x or 0, y or 0, 0)
	end
	local model = Instance.new("Model")
	model.Name = "Cell"
	model:SetAttribute("Hall", hall)
	model.Parent = parent
	-- передняя стена с аркой 12 × 12,2 (в галерее чуть уже): выше начинается свод галереи
	local W, H, OPEN = 12 * k, 6.2, 12.2
	local width = 2 * Map.RING_IN * TAN + 0.6
	local side = (width - W) / 2
	for _, s in ipairs({ -1, 1 }) do
		part(model, "Wall", v3(side, TOP, 2), polar(Map.RING_IN, TOP / 2, s * (W + side) / 2), C.stone, M.Sandstone)
	end
	part(model, "Wall", v3(W, TOP - OPEN, 2), polar(Map.RING_IN, (OPEN + TOP) / 2), C.stone, M.Sandstone)
	Build.vault(model, polar(Map.RING_IN), W, H)
	local plaque = trim(model, "Plaque", v3(8.6, 1.9, 0.5), polar(Map.RING_IN, 14.95) * CFrame.new(0, 0, -1.24), C.dark, M.Slate)
	Build.sign(plaque, Enum.NormalId.Front, Map.roman(hall) .. " · " .. Rules.Levels[hall].name, 54, C.gold)
	-- у арки справа доска, у первой над именем: её текст у каждого игрока свой (ArenaHub)
	local board = trim(model, "Board", hall == 1 and v3(8, 2.2, 0.4) or v3(7, 4.2, 0.4),
		(hall == 1 and polar(Map.RING_IN, 17.7) or polar(Map.RING_IN, 5.7, 10.9)) * CFrame.new(0, 0, -1.3), C.darkWood, M.WoodPlanks)
	Build.sign(board, Enum.NormalId.Front, "", 40)
	Build.torch(model, polar(Map.RING_IN, 6.6, hall == 1 and -8.75 or -11.4) * CFrame.new(0, 0, -1), hall % 2 == 1 and "keep" or true)
	for _, s in ipairs(hall == 1 and { -1, 1 } or {}) do -- у арок галереи боковые стены общие, эта комната стоит отдельно
		part(model, "Wall", v3(2, TOP, Map.RING_IN - Map.CELL_BACK + 1),
			polar((Map.RING_IN + Map.CELL_BACK) / 2, TOP / 2, s * ((Map.RING_IN + Map.CELL_BACK) / 2 * TAN + 0.5)) * CFrame.Angles(0, -s * math.rad(STEP / 2), 0), C.stone, M.Cobblestone)
	end
	-- задняя стена
	part(model, "Wall", v3(2 * Map.CELL_BACK * TAN + 1, TOP, 2), polar(Map.CELL_BACK - 1, TOP / 2), C.dark, M.Cobblestone)
	-- решётка перед спящим
	local bars = 2 * Map.BARS * TAN - 0.6
	for i = 0, 7 do
		round(model, "Bar", 0.5, TOP, polar(Map.BARS, TOP / 2, (i / 7 - 0.5) * (bars - 1)), C.iron, M.Metal)
	end
	for _, y in ipairs({ 5, 12 }) do
		trim(model, "Bar", v3(bars, 0.5, 0.35), polar(Map.BARS, y), C.iron, M.Metal)
	end
	Build.block(model, "BarsBlock", v3(bars + 1, TOP, 1), polar(Map.BARS, TOP / 2))
	-- платформа на цепях, над ней люк, из него дневной свет арены
	local P = Map.PAD
	-- вровень с полом и без столкновений: герой с низкими ногами упирается даже в ступеньку 0,5
	local pad = trim(model, "Pad", v3(P * k, 0.5, P), at * Map.pad(hall) * CFrame.new(0, -0.13, 0), C.wood, M.WoodPlanks)
	pad:SetAttribute("Hall", hall)
	trim(model, "PadGlow", v3((P + 1) * k, 0.24, P + 1), at * Map.pad(hall) * CFrame.new(0, -0.035, 0), C.gold, M.Neon)
	for _, x in ipairs({ -1, 1 }) do
		trim(model, "PadIron", v3(0.7, 0.2, P), at * Map.pad(hall) * CFrame.new(x * 3.2 * k, 0.06, 0), C.iron, M.Metal)
		for _, z in ipairs({ -1, 1 }) do
			round(model, "Chain", 0.35, TOP, at * Map.pad(hall) * CFrame.new(x * (P / 2 - 0.4) * k, TOP / 2, z * (P / 2 - 0.4)), C.iron, M.Metal)
		end
	end
	local hatch = trim(model, "Hatch", v3(P, 0.3, P), at * Map.pad(hall) * CFrame.new(0, TOP - 0.1, 0), rgb(255, 226, 170), M.Neon)
	Build.light(hatch, rgb(255, 214, 150), 22, 1.4)
	-- факелы в комнате: на боковых стенах, наклонённых к середине
	for _, s in ipairs({ -1, 1 }) do
		local wall = polar(74, 7.5, s * (74 * TAN - 1)) * CFrame.Angles(0, s * (math.pi / 2 - math.rad(STEP / 2)), 0)
		Build.torch(model, wall, s == 1 and "keep" or nil)
	end
	return pad
end

------------------------------------------------------------------
-- Лавка огра. Самого огра ставит Trials: тело у него тролля, из Monsters
------------------------------------------------------------------
local function buildStall(parent, at)
	local model = Instance.new("Model")
	model.Name = "OgreStall"
	model.Parent = parent
	local cf = at * Map.SELLER
	local counter = part(model, "Counter", v3(15, 3.6, 2.6), cf * CFrame.new(0, 1.8, -4.4), C.wood, M.WoodPlanks)
	part(model, "CounterTop", v3(16, 0.5, 3.4), cf * CFrame.new(0, 3.8, -4.4), C.darkWood, M.Wood)
	Build.block(model, "StallBlock", v3(16, 12, 8), cf * CFrame.new(0, 6, 0.4))
	for _, x in ipairs({ -8, 8 }) do
		round(model, "Pole", 0.7, 13, cf * CFrame.new(x, 6.5, -5.4), C.wood, M.Wood)
	end
	for i = -2, 2 do -- полосатый навес
		trim(model, "Awning", v3(3.45, 0.3, 8), cf * CFrame.new(i * 3.4, 13.2, -2.2) * CFrame.Angles(math.rad(-12), 0, 0),
			i % 2 == 0 and C.red or C.cream, M.Fabric)
	end
	local board = trim(model, "ShopBoard", v3(13, 2.2, 0.4), cf * CFrame.new(0, 11.2, -6), C.darkWood, M.WoodPlanks)
	Build.sign(board, Enum.NormalId.Front, "Огр-оружейник", 60, C.gold)
	-- товар: оружие на прилавке, бочка с древками, мешок монет
	for i, level in ipairs({ 3, 6, 8 }) do
		Build.weapon(model, cf * CFrame.new(-8.4 + i * 3.2, 4.3, -3.6) * CFrame.Angles(math.rad(-90), 0, math.rad(i * 9 - 16)), level, true)
	end
	round(model, "Barrel", 3, 3.8, cf * CFrame.new(10.4, 1.9, -4), C.wood, M.WoodPlanks)
	round(model, "Hoop", 3.15, 0.4, cf * CFrame.new(10.4, 2.8, -4), C.iron, M.Metal)
	for i = 1, 3 do
		Build.weapon(model, cf * CFrame.new(9.6 + i * 0.4, 2.2, -4.4 + i * 0.3) * CFrame.Angles(math.rad(8 - i * 5), i, math.rad(i * 8 - 16)), i * 2, true)
	end
	ball(model, "Sack", 1.7, cf * CFrame.new(5.6, 4.7, -4.2), rgb(176, 142, 92), M.Fabric)
	round(model, "Coins", 1, 0.5, cf * CFrame.new(3.9, 4.3, -5), C.gold, M.Metal)
	Build.torch(model, cf * CFrame.new(-6.2, 8, 4.4), "keep")
	-- кнопку слушает клиент (LobbyShopUI): та же лавка, что у гоблина в лобби
	local pp = Build.prompt(counter, "Открыть лавку", "Огр-оружейник: манекены и зелья")
	pp.Name = "MerchantShop"
	pp.MaxActivationDistance = 12
	return cf
end

------------------------------------------------------------------
-- Всё вместе. origin — центр арены на полу подземелья
------------------------------------------------------------------
function Hypogeum.build(origin, parent)
	local at = CFrame.new(origin)
	local root = Instance.new("Model")
	root.Name = "Hypogeum"
	root:SetAttribute("At", at) -- от неё клиент ведёт дорожку к цели (ArenaGuide)
	root.Parent = parent
	local hall = Map.HALL
	local w, z0, z1 = hall.x, hall.z0, hall.z1
	local function wall(name, a, b, color, material) -- стена по полу от точки до точки, толщина 2
		local mid, d = (a + b) / 2, b - a
		local p = v3(mid.X, TOP / 2, mid.Z)
		return part(root, name, v3(2, TOP, d.Magnitude + 1.6), at * CFrame.lookAt(p, p + d), color or C.stone, material or M.Sandstone)
	end

	-- пол и потолок по одной плите
	local z2 = Map.RING_OUT + 4
	part(root, "Floor", v3(212, 2, z2 - z0 + 4), at * CFrame.new(0, -1, (z0 - 4 + z2) / 2), C.floor, M.Cobblestone)
	part(root, "Ceiling", v3(212, 2, z2 - z0 + 4), at * CFrame.new(0, TOP + 1, (z0 - 4 + z2) / 2), C.dark, M.Cobblestone)

	-- главная комната
	local gap = Map.PASSAGE -- проходы в боковых стенах ведут в галерею
	local near, open = gap.z + gap.half, gap.z - gap.half
	wall("Wall", v3(-w, 0, z0 - 1), v3(w, 0, z0 - 1))
	local corner = Map.RING_IN / math.cos(math.rad(Map.CELL_STEP / 2)) * math.sin(math.rad(45))
	local first = Map.RING_IN * math.tan(math.rad(Map.cellStep(1) / 2)) -- посреди северной стены арка первого уровня, её стену ставит buildCell
	for _, s in ipairs({ -1, 1 }) do
		wall("Wall", v3(s * first, 0, z1 + 1), v3(s * corner, 0, z1 + 1))
	end
	local out = Map.RING_OUT / math.cos(math.rad(Map.CELL_STEP / 2)) * math.sin(math.rad(45))
	for _, s in ipairs({ -1, 1 }) do
		wall("Wall", v3(s * (w + 1), 0, z0), v3(s * (w + 1), 0, open))
		wall("Wall", v3(s * (w + 1), 0, -84), v3(s * out, 0, -out))
		-- вход в галерею: простенок, столбы и балка
		part(root, "Wall", v3(2, TOP, z1 - near), at * CFrame.new(s * (w + 1), TOP / 2, (z1 + near) / 2), C.stone, M.Sandstone)
		for _, z in ipairs({ open - 0.6, near + 0.6 }) do
			part(root, "Pillar", v3(2.6, 7.6, 1.6), at * CFrame.new(s * (w + 0.9), 3.8, z), C.light, M.Limestone)
		end
		part(root, "Lintel", v3(2, TOP - 15.1, near - open), at * CFrame.new(s * (w + 1), (TOP + 15.1) / 2, gap.z), C.light, M.Limestone)
		Build.vault(root, at * CFrame.new(s * (w + 1), 0, gap.z) * CFrame.Angles(0, math.pi / 2, 0), gap.half * 2, 7.6)
		local way = trim(root, "WayBoard", v3(0.3, 1.8, 10), at * CFrame.new(s * (w - 0.9), 18.4, gap.z), C.darkWood, M.Wood)
		Build.sign(way, s < 0 and Enum.NormalId.Right or Enum.NormalId.Left, s > 0 and "Арки II – " .. Map.roman(Map.CELLS) or "К арке " .. Map.roman(Map.CELLS), 50, C.gold)
	end
	-- колонны, балки под потолком, песчаная дорожка от входа к манекенам
	for _, x in ipairs({ -34.8, -11.6, 11.6, 34.8 }) do
		part(root, "Column", v3(4, TOP, 4), at * CFrame.new(x, TOP / 2, -91), C.light, M.Limestone)
		trim(root, "ColumnFoot", v3(5.6, 1.2, 5.6), at * CFrame.new(x, 0.6, -91), C.dark, M.Limestone)
		trim(root, "ColumnHead", v3(5.6, 1.2, 5.6), at * CFrame.new(x, TOP - 2.4, -91), C.dark, M.Limestone)
		trim(root, "Beam", v3(1.6, 1.8, z1 - z0), at * CFrame.new(x, TOP - 0.9, (z0 + z1) / 2), C.darkWood, M.Wood)
		Build.torch(root, at * CFrame.new(x, 8, -93), (x == -11.6 or x == 34.8) and "keep" or true)
		Build.torch(root, at * CFrame.new(x, 8, -89) * CFrame.Angles(0, math.pi, 0))
	end
	trim(root, "Path", v3(14, 0.08, 46), at * CFrame.new(0, 0.04, -85), C.sand, M.Sand)
	-- столбы свода у стен
	for i = 0, 5 do
		local x = (i - 2.5) * Map.BAY
		for _, z in ipairs({ z0, z1 }) do
			part(root, "Pillar", v3(4, TOP, 4), at * CFrame.new(x, TOP / 2, z), C.light, M.Limestone)
		end
	end
	for _, s in ipairs({ -1, 1 }) do
		part(root, "Pillar", v3(4, TOP, 4), at * CFrame.new(s * w, TOP / 2, -91), C.light, M.Limestone)
	end
	-- помост со статуей гладиатора напротив первой арки и жаровни по сторонам
	part(root, "StatueStep", v3(14.8, 1.6, 5), at * CFrame.new(0, 0.8, z0 + 2.2), C.light, M.Limestone)
	part(root, "Pedestal", v3(6.8, 3.1, 5), at * CFrame.new(0, 3.1, z0), C.light, M.Limestone)
	trim(root, "StatueBody", v3(2.4, 5, 1.6), at * CFrame.new(0, 7.1, z0 + 0.2), C.bronze, M.Metal)
	trim(root, "StatueShield", v3(2.4, 3.4, 0.4), at * CFrame.new(-1.6, 7, z0 + 1.4), C.bronze, M.Metal)
	ball(root, "StatueHead", 1.6, at * CFrame.new(0, 10.4, z0 + 0.2), C.bronze, M.Metal)
	for _, s in ipairs({ -1, 1 }) do
		part(root, "BrazierLeg", v3(2, 4.4, 2), at * CFrame.new(s * 9, 2.2, -116.5), C.iron, M.Metal)
		Build.light(ball(root, "Torch", 2, at * CFrame.new(s * 9, 5.4, -116.5), C.fire, M.Neon), C.fire, 24, 1.8, true)
	end
	-- портал в лобби: арка в левой стене, напротив лавки огра
	local exit = at * Map.EXIT
	Build.vault(root, exit * CFrame.new(0, 0, 0.6), 11.2, 9.4, C.light)
	local veil = trim(root, "ExitVeil", v3(11, 14.6, 0.3), exit * CFrame.new(0, 7.3, 0.9), rgb(120, 170, 255), M.Neon)
	veil.Transparency = 0.35
	local exitBoard = trim(root, "ExitBoard", v3(7, 1.7, 0.3), exit * CFrame.new(0, 18.4, -0.4), C.darkWood, M.Wood)
	Build.sign(exitBoard, Enum.NormalId.Front, "Выход с Арены", 60)
	local exitPrompt = Build.prompt(veil, "Выйти с Арены", "Арена гладиаторов")
	exitPrompt.MaxActivationDistance = 12
	-- слова над статуей
	local motto = trim(root, "Motto", v3(10, 2.6, 0.3), at * CFrame.new(0, 18.2, z0 + 0.9) * CFrame.Angles(0, math.pi, 0), C.dark, M.Slate)
	Build.sign(motto, Enum.NormalId.Front, "Идущие на бой приветствуют тебя", 60, C.gold)

	-- галерея: наружная стена, факелы напротив простенков
	for i = 0, Map.SLOTS do
		local deg = Map.slotAngle(i)
		local cf = at * Map.polar(deg, Map.RING_OUT + 1)
		part(root, "Wall", v3(2 * Map.RING_OUT * TAN + 1.4, TOP, 2), cf * CFrame.new(0, TOP / 2, 0), C.stone, M.Sandstone)
		trim(root, "Base", v3(2 * Map.RING_OUT * TAN, 1.6, 0.6), cf * CFrame.new(0, 0.8, 1.2), C.dark, M.Limestone)
		-- у стыка сегментов полуколонна с факелом
		local joint = at * Map.polar(deg + Map.CELL_STEP / 2, Map.RING_OUT + 1.4)
		if i < Map.SLOTS then
			part(root, "Pillar", v3(3, TOP, 2.4), joint * CFrame.new(0, TOP / 2, 0), C.light, M.Limestone)
			Build.torch(root, joint * CFrame.new(0, 7.4, 1.2) * CFrame.Angles(0, math.pi, 0), i % 3 == 1 and "keep" or i % 3 == 0 and true or nil)
		end
	end
	for i = 0, Map.SLOTS do -- глухие простенки у главной комнаты
		if Map.isOpenSlot(i) then
			continue
		end
		local cf = at * Map.polar(Map.slotAngle(i), Map.RING_IN)
		part(root, "Wall", v3(2 * Map.RING_IN * TAN + 0.6, TOP, 2), cf * CFrame.new(0, TOP / 2, 0), C.stone, M.Sandstone)
		for _, x in ipairs({ -7, 7 }) do
			round(root, "WallShield", 4.6, 0.4, cf * CFrame.new(x, 9, -1.2) * CFrame.Angles(math.rad(90), 0, 0), x < 0 and C.red or C.bronze, M.Metal)
			ball(root, "WallShieldBoss", 1.4, cf * CFrame.new(x, 9, -1.4), C.gold, M.Metal)
		end
		Build.torch(root, cf * CFrame.new(0, 7, -1), true)
	end

	-- комнаты уровней и стены между ними
	local pads = {}
	for i = 1, Map.CELLS do
		pads[i] = buildCell(root, at, i)
	end
	for i = -1, Map.CELLS - 2 do
		local deg = Map.slotAngle(i) + Map.CELL_STEP / 2
		local len = Map.RING_IN - Map.CELL_BACK + 3
		part(root, "Wall", v3(2, TOP, len), at * Map.polar(deg, (Map.RING_IN + Map.CELL_BACK) / 2) * CFrame.new(0, TOP / 2, 0), C.stone, M.Cobblestone)
	end

	local spots = {}
	for i, cf in ipairs(Map.Spots) do
		spots[i] = buildSpot(root, at * cf)
		Hypogeum.dressSpot(spots[i], nil)
	end
	local sleepers = Instance.new("Folder")
	sleepers.Name = "Sleepers"
	sleepers.Parent = root

	return {
		model = root,
		at = at,
		pads = pads,
		spots = spots,
		sleepers = sleepers,
		seller = buildStall(root, at),
		exitPrompt = exitPrompt,
		spawn = at * Map.SPAWN * CFrame.new(0, 3.5, 0),
	}
end

return Hypogeum
