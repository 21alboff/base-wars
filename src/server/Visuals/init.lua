-- ModuleScript "Visuals" -> ServerScriptService.Server
-- Вся графика игры. Сервер вызывает только эти функции, логика боя про графику не знает.
--   Kit        — палитра, материалы, «кисти» для сборки моделей
--   TerrainGen — рельеф, вода, свет
--   Nature     — деревья, камни, трава, цветы, камыш
--   Roads      — мосты, изгороди, фонари, указатели, лагерные мелочи вдоль дорог
--   Castle     — стены, ворота, Цитадель с крышей-штабом, казарма, башни линий
--   Units      — модели юнитов четырёх классов и четырёх рангов

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Geo = require(Shared:WaitForChild("MapGeo")).new(Config)

local Kit = require(script.Kit)
local TerrainGen = require(script.TerrainGen)
local Nature = require(script.Nature)
local Roads = require(script.Roads)
local Castle = require(script.Castle)
local Units = require(script.Units)

local Map = Config.Map

local Visuals = {}
Visuals.TeamColors = Kit.Team
Visuals.Geo = Geo

local gateFrames = { {}, {} } -- gateFrames[side][lane] = CFrame проёма ворот

local function facingOf(side)
	return side == 1 and 1 or -1
end

-- Строит мир один раз на запуск сервера: рельеф, вода, свет, природа, дороги и стены замков.
-- options.nature = false пропускает растительность (для быстрых проверок).
function Visuals.buildWorld(options)
	options = options or {}
	local world = Instance.new("Folder")
	world.Name = "World"
	world.Parent = workspace
	TerrainGen.applyLighting()
	TerrainGen.build(Geo, Config)
	if options.nature ~= false then
		Nature.scatter(world, Geo, Config)
	end
	Roads.build(world, Geo, Config)
	for side = 1, 2 do
		gateFrames[side] = Castle.buildStatic(world, side, Geo, Config)
		local c = Visuals.citadelFrame(side)
		Castle.roofBarrier(world, c, side)
	end
	Kit.trimShadows(world, Config.Graphics and Config.Graphics.ShadowMinSize or 3)
	return world
end

-- Точка на земле под центром Цитадели, лицом к врагу
function Visuals.citadelFrame(side)
	local f = facingOf(side)
	local p = Vector3.new(-f * Map.CitadelX, Map.BaseHeight, 0)
	return CFrame.lookAt(p, p + Vector3.new(f, 0, 0))
end

-- Куда ставить игрока в начале хода: крыша Цитадели, за столом с картой, лицом к полю боя
function Visuals.roofSpawn(side)
	return Visuals.citadelFrame(side) * CFrame.new(0, Castle.RoofY + 3.5, 1.5)
end

-- Центр крыши и её полуразмер: сервер проверяет, что игрок не ушёл с крыши до подтверждения
function Visuals.roofBounds(side)
	local c = Visuals.citadelFrame(side) * CFrame.new(0, Castle.RoofY, 0)
	return c.Position, 13.5
end

-- Створки ворот на новый матч. Возвращает gates[side][lane] = { root = Part, closed = CFrame, open = CFrame }.
function Visuals.buildGates(parent)
	local gates = { {}, {} }
	for side = 1, 2 do
		for lane = 1, 3 do
			local cf = gateFrames[side][lane]
			if cf then
				local root = Castle.buildGate(parent, cf, Map.GateWidth, side)
				gates[side][lane] = { root = root, closed = root.CFrame, open = root.CFrame * CFrame.new(0, 10.4, 0) }
			end
		end
	end
	return gates
end

-- Собирает постройку боя (башня линии, казарма, Цитадель). Возвращает невидимую корневую деталь и модель.
function Visuals.buildBuilding(e, parent)
	local model = Instance.new("Model")
	model.Name = e.btype
	local groundY = Geo.heightAt(e.x, e.z)
	if e.btype ~= "Tower" or e.isGateTower then
		groundY = Map.BaseHeight
	end
	local ground = Vector3.new(e.x, groundY, e.z)
	local root = Kit.newPart(model, Vector3.new(e.size[1], e.size[2], e.size[3]),
		CFrame.new(ground + Vector3.new(0, e.size[2] / 2, 0)), Kit.C.white)
	root.Name = "Root"
	root.Transparency = 1
	model.PrimaryPart = root

	local f = facingOf(e.side)
	local origin = CFrame.lookAt(ground, ground + Vector3.new(f, 0, 0))
	if e.isGateTower then
		origin = CFrame.lookAt(ground, ground + Vector3.new(e.nx, 0, e.nz)) -- лицом наружу от своей грани стены
	end
	local rng = Random.new(math.floor(e.x * 13 + e.z * 7) + 500)
	if e.btype == "Tower" then
		Castle.tower(Kit.new(model, origin * CFrame.new(0, -0.6, 0), 1, nil), e.side, rng)
	elseif e.btype == "Barracks" then
		Castle.barracks(Kit.new(model, origin, 1, nil), e.side, rng)
	else
		Castle.citadel(Kit.new(model, origin, 1, nil), e.side, rng)
	end
	Kit.trimShadows(model, Config.Graphics and Config.Graphics.ShadowMinSize or 3)
	model.Parent = parent
	return root, model
end

-- Руины на месте разрушенной постройки
function Visuals.buildRubble(e, parent)
	local model = Instance.new("Model")
	model.Name = "Rubble"
	local groundY = (e.btype == "Tower") and Geo.heightAt(e.x, e.z) or Map.BaseHeight
	local rng = Random.new(math.floor(e.x * 5 + e.z * 3) + 900)
	Castle.rubble(Kit.new(model, CFrame.new(e.x, groundY - 0.3, e.z), 1, nil), e.size, rng)
	model.Parent = parent
	return model
end

-- Собирает модель юнита. rootCFrame — центр «коробки» юнита, как её считает сервер.
function Visuals.buildUnit(e, rootCFrame, parent)
	return Units.build(e, rootCFrame, parent, Config)
end

return Visuals
