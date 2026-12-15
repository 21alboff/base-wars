-- ModuleScript "Visuals" -> ServerScriptService.Server
-- Вся графика игры. Сервер вызывает только эти функции, логика боя про графику не знает.
--   Kit        — палитра, материалы, «кисти» для сборки моделей
--   TerrainGen — рельеф, вода, свет
--   Nature     — деревья, камни, трава, цветы, камыш
--   Roads      — мосты, изгороди, фонари, указатели, лагерные мелочи вдоль дорог
--   Castle     — стены, ворота, Цитадель с крышей-штабом, казарма, башни линий
--   Units      — модели юнитов четырёх классов и четырёх рангов
--   RaceStyles — вид каждой расы: палитра, материалы, свои модели юнитов
--   HDModels   — готовые HD-модели из ServerStorage.HDModels вместо моделей из деталей

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Geo = require(Shared:WaitForChild("MapGeo")).new(Config)

local Kit = require(script.Kit)
local TerrainGen = require(script.TerrainGen)
local Nature = require(script.Nature)
local Roads = require(script.Roads)
local Landmarks = require(script.Landmarks)
local Castle = require(script.Castle)
local Units = require(script.Units)
local HDModels = require(script.HDModels)
local RaceStyles = require(script.RaceStyles)
local Races = require(Shared:WaitForChild("Races"))

local Map = Config.Map

local Visuals = {}
Visuals.TeamColors = Kit.Team
Visuals.Geo = Geo
Visuals.Landmarks = Landmarks

local gateFrames = { {}, {} } -- gateFrames[side][lane] = CFrame проёма ворот
local worldFolder = nil
local castleModels = { nil, nil } -- статичный замок каждой стороны
local castleRace = { nil, nil } -- раса, под которую он сейчас построен

-- Раса каждой стороны в текущем матче
Visuals.sideRace = { Races.Default, Races.Default }

local function styleOf(side)
	return RaceStyles.get(Visuals.sideRace[side])
end

local function facingOf(side)
	return side == 1 and 1 or -1
end

-- Строит мир один раз на запуск сервера: рельеф, вода, свет, природа, дороги и стены замков.
-- options.nature = false пропускает растительность (для быстрых проверок).
function Visuals.buildWorld(options)
	options = options or {}
	HDModels.loadAssets() -- модели из облака (Shared.HDAssets) → ServerStorage.HDModels
	local world = Instance.new("Folder")
	world.Name = "World"
	world.Parent = workspace
	TerrainGen.applyLighting()
	TerrainGen.build(Geo, Config)
	local sites = Landmarks.sites(Geo, Config)
	if options.nature ~= false then
		Nature.scatter(world, Geo, Config, sites)
	end
	Roads.build(world, Geo, Config)
	Landmarks.build(world, Geo, Config, sites)
	worldFolder = world
	for side = 1, 2 do
		Visuals.buildCastle(side)
		local c = Visuals.citadelFrame(side)
		Castle.roofBarrier(world, c, side)
	end
	Kit.trimShadows(world, Config.Graphics and Config.Graphics.ShadowMinSize or 3)
	return world
end

-- Строит (или перестраивает) стены, ворота и двор замка стороны под её расу.
-- Если замок уже стоит в нужной расе, ничего не делает.
function Visuals.buildCastle(side)
	local race = Visuals.sideRace[side]
	if not worldFolder or (castleModels[side] and castleRace[side] == race) then
		return
	end
	if castleModels[side] then
		castleModels[side]:Destroy()
		castleModels[side] = nil
	end
	local holder = Instance.new("Folder")
	gateFrames[side] = Kit.withStyle(styleOf(side), Castle.buildStatic, holder, side, Geo, Config)
	local model = holder:GetChildren()[1]
	if model then
		Kit.trimShadows(model, Config.Graphics and Config.Graphics.ShadowMinSize or 3)
		model.Parent = worldFolder
	end
	holder:Destroy()
	castleModels[side] = model
	castleRace[side] = race
end

-- Расы сторон на новый матч: запоминает их и перестраивает замки, где раса сменилась
function Visuals.setRaces(race1, race2)
	for side, race in ipairs({ race1, race2 }) do
		Visuals.sideRace[side] = Races.List[race] and race or Races.Default -- кандидатов тоже можно построить (для рендеров)
		Visuals.buildCastle(side)
	end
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
				local root = Kit.withStyle(styleOf(side), Castle.buildGate, parent, cf, Map.GateWidth, side)
				local open = root.CFrame * CFrame.new(0, 10.4, 0)
				-- По этим меткам клиент открывает свои ворота перед своим игроком (GateDoors.client.lua)
				local model = root.Parent
				model:SetAttribute("Side", side)
				model:SetAttribute("Lane", lane)
				model:SetAttribute("ClosedCFrame", root.CFrame)
				model:SetAttribute("OpenCFrame", open)
				gates[side][lane] = { root = root, closed = root.CFrame, open = open }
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
	local hd = HDModels.find(Visuals.sideRace[e.side], e.btype)
	local interior = hd and HDModels.find(Visuals.sideRace[e.side], e.btype .. "_Interior")
	Kit.withStyle(styleOf(e.side), function()
		if e.btype == "Citadel" then
			-- у Цитадели HD-модель заменяет только корпус: крыша-штаб со столом, парапетом и лестницей остаётся общей
			local body = hd and function()
				return HDModels.building(hd, model, origin, { e.size[1], Castle.RoofY - 2, e.size[3] }, e.side, interior,
					{ roof = Castle.RoofY - 2 })
			end
			Castle.citadel(Kit.new(model, origin, 1, nil), e.side, rng, body)
		elseif hd and HDModels.building(hd, model, origin, e.size, e.side, interior) then
			return
		elseif e.btype == "Tower" then
			Castle.tower(Kit.new(model, origin * CFrame.new(0, -0.6, 0), 1, nil), e.side, rng)
		else
			Castle.barracks(Kit.new(model, origin, 1, nil), e.side, rng)
		end
	end)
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
	Kit.withStyle(styleOf(e.side), Castle.rubble, Kit.new(model, CFrame.new(e.x, groundY - 0.3, e.z), 1, nil), e.size, rng)
	model.Parent = parent
	return model
end

-- Собирает модель юнита. rootCFrame — центр «коробки» юнита, как её считает сервер.
function Visuals.buildUnit(e, rootCFrame, parent)
	local style = styleOf(e.side)
	local hd = not e.isMilitia and HDModels.find(Visuals.sideRace[e.side], e.class)
	local root, model
	if hd then
		root, model = Kit.withStyle(style, HDModels.unit, e, rootCFrame, parent, Config, hd)
	else
		root, model = Kit.withStyle(style, Units.build, e, rootCFrame, parent, Config, style.units)
	end
	-- клиенту (BattleFX): чей боец, на какой линии и какой он модели — от этого его движения и характер
	if model then
		model:SetAttribute("Kind", tostring(Visuals.sideRace[e.side]) .. "_" .. e.class)
		model:SetAttribute("Side", e.side)
		model:SetAttribute("Lane", e.lane)
	end
	return root, model
end

return Visuals
