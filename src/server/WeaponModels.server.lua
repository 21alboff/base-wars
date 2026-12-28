-- Script "WeaponModels" -> ServerScriptService.Server
-- Модели оружия героев (посох, длинный меч, кинжал) для игроков. HD-модели лежат в ServerStorage, клиент их
-- не видит, поэтому каждая часть Weapon_* копируется в ReplicatedStorage.WeaponModels: рамка части — кулак героя
-- в нуле, ось оружия +Y (размеры — Shared.WeaponShapes). Надевает их на оружие WeaponLook.client.lua.
-- Так же раздаются модели скелета и костяной стены Necro_* (Shared.NecroShapes, надевает NecroLook.client.lua),
-- птицы лобби Bird_* (Shared.BirdShapes, двигает LobbyLife.client.lua)
-- и камни с клыками для ударов Fx_* (Shared.FxShapes, ставит StrikeFx), окна, наводчик и ракета ходячего города City_* (Shared.CityShapes, CityFx), бомба и обруч труппы Circus_* (Shared.CircusShapes, CircusFx),
-- рыбина и шлем йети Yeti_* (Shared.YetiShapes, YetiFx).
-- Кочки луговой травы Meadow_* попадают в ReplicatedStorage.GrassModels вместо запасных шаблонов (ставит Grass.client.lua).
-- Оружие арены Arena_Arms_* уходит в ReplicatedStorage.ArenaArms (Shared.ArenaWeapons): его видно в окне оружейной.
-- Трон огра, крысолюд-носильщик Boss_* и сидящий огр уходят в ReplicatedStorage.BossProps (ставит ThroneShow): рост из PROPS, подошва в нуле;
-- у сидящего в нуле земля под серединой сиденья (размер — Shared.CreepShapes).
-- Часть не загрузилась — папка останется без неё, и клиент покажет оружие, собранное из простых деталей.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local HDModels = require(script.Parent:WaitForChild("Visuals"):WaitForChild("HDModels"))
local Shared = ReplicatedStorage:WaitForChild("Shared")
local ArenaWeapons = require(Shared:WaitForChild("ArenaWeapons"))
local Shapes = table.clone(require(Shared:WaitForChild("WeaponShapes")))
for name, shape in pairs(require(Shared:WaitForChild("NecroShapes"))) do
	Shapes[name] = shape
end
for name, shape in pairs(require(Shared:WaitForChild("FxShapes"))) do
	Shapes[name] = shape
end
for name, shape in pairs(require(Shared:WaitForChild("CityShapes"))) do
	Shapes[name] = shape
end
for name, shape in pairs(require(Shared:WaitForChild("CircusShapes"))) do
	Shapes[name] = shape
end
for name, shape in pairs(require(Shared:WaitForChild("YetiShapes"))) do
	Shapes[name] = shape
end
for name, shape in pairs(require(Shared:WaitForChild("BirdShapes"))) do
	Shapes[name] = shape
end

Shapes.Paladin_Light = { size = { 2, 2, 0.5 }, center = { 0, 0, 0.25 } } -- карточка с золотой раскраской паладина: её берёт PaladinFx

local out = Instance.new("Folder")
out.Name = "WeaponModels"
out.Parent = ReplicatedStorage

local function share(name)
	local shape = Shapes[name]
	if not shape or out:FindFirstChild(name) then
		return
	end
	local m, parts = HDModels.fitExact(name, CFrame.new(), shape, 1)
	if not m then
		return
	end
	for _, p in ipairs(parts) do
		p.CastShadow = false
	end
	m.Name = name
	m.Parent = out
end

-- Кочка травы: сетка из облака, а картинка с шаблона в файле места: скриптом картинку SurfaceAppearance не задать
local grass = ReplicatedStorage:FindFirstChild("GrassModels")
local function shareGrass(name)
	local spare = grass and grass:FindFirstChild(name)
	local cloud = ServerStorage.HDModels:FindFirstChild(name)
	local mesh = cloud and (cloud:IsA("MeshPart") and cloud or cloud:FindFirstChildWhichIsA("MeshPart", true))
	local skin = spare and spare:FindFirstChild("Skin")
	if not mesh or not skin or spare:GetAttribute("Cloud") then
		return
	end
	local p = mesh:Clone()
	p:ClearAllChildren()
	p.Name = name
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Material = spare.Material
	p.Color = spare.Color
	skin:Clone().Parent = p
	p:SetAttribute("Cloud", true)
	spare:Destroy()
	p.Parent = grass
end

local function shareArms(child)
	local level = tonumber(string.match(child.Name, "^Arena_Arms_(%d+)$"))
	local mesh = level and (child:IsA("BasePart") and child or child:FindFirstChildWhichIsA("BasePart", true))
	if mesh then
		ArenaWeapons.publish(level, mesh, tonumber(child:GetAttribute("Yaw")) or 0, ServerStorage:FindFirstChild("ArenaArmsSkin"))
	end
end

-- Действующие лица выхода босса: показывает их только клиент
local SITTER = "Creep_OgreSit"
local PROPS = { Boss_Porter = 5, Boss_Throne = 8.09, [SITTER] = 0, Ult_BoneGiant = 0, Ult_Arumagus = 0 } -- исполин и Арумагус: тела ультимейтов (UltShow, FormShow)
local props = Instance.new("Folder")
props.Name = "BossProps"
props.Parent = ReplicatedStorage
local function shareProp(name)
	if not PROPS[name] or props:FindFirstChild(name) then
		return
	end
	local m
	if name == SITTER then
		m = HDModels.fitExact(name, CFrame.new(0, 5, 0), require(Shared:WaitForChild("CreepShapes"))[name], 1)
		if m then
			m.PrimaryPart, m.WorldPivot = nil, CFrame.new()
		end
	elseif PROPS[name] == 0 then
		m = HDModels.fitExact(name, CFrame.new(), require(Shared:WaitForChild("CreepShapes"))[name], 1)
		if m then
			m.PrimaryPart, m.WorldPivot = nil, CFrame.new() -- подошва в нуле, лицом в -Z
		end
	else
		m = HDModels.actor(name, CFrame.new(), { height = PROPS[name] })
	end
	if m then
		m.Name = name
		local count = 0
		for _, d in ipairs(m:GetDescendants()) do
			count += (d:IsA("MeshPart") or d:IsA("Bone")) and 1 or 0
		end
		m:SetAttribute("Pieces", count) -- клиент ждёт столько сеток и костей: модель приезжает по частям (UltBody)
		m.Parent = props
	end
end

-- модели из облака подъезжают по одной уже после старта
local folder = ServerStorage:WaitForChild("HDModels", 60)
if folder then
	folder.ChildAdded:Connect(function(child)
		share(child.Name)
		shareGrass(child.Name)
		shareArms(child)
		shareProp(child.Name)
	end)
	for _, child in ipairs(folder:GetChildren()) do
		shareArms(child)
	end
	for name in pairs(Shapes) do
		share(name)
	end
	for name in pairs(PROPS) do
		shareProp(name)
	end
	for _, spare in ipairs(grass and grass:GetChildren() or {}) do
		shareGrass(spare.Name)
	end
end
