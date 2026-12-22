-- ModuleScript "TerrainGen" -> Visuals
-- Лепит настоящий рельеф Roblox (Terrain): долину реки с водой, плато замков, холмы и горы по краям.
-- Материалы рельефа (трава, камень, песок, вода) — встроенные реалистичные текстуры движка.

local Lighting = game:GetService("Lighting")

local LobbyCastle = require(script.Parent:WaitForChild("LobbyCastle"))
local LobbyCity = require(script.Parent:WaitForChild("LobbyCity"))

local TerrainGen = {}

local STEP = 4 -- размер ячейки рельефа, совпадает с сеткой вокселей Roblox
local BOTTOM = -28

local function try(fn)
	pcall(fn)
end

-- Материал столбика земли по его месту, высоте и крутизне
local function pickMaterial(Geo, Map, x, z, h, slope)
	local M = Enum.Material
	local ax = math.abs(x)
	local laneD, lane = Geo.laneDist(x, z)
	local riverD = math.abs(x - Geo.riverX(z))
	local patch = math.noise(x / 17 + 5.5, z / 17 - 2.5)

	if Geo.inCastle(x, z, 1) then
		return (patch > 0.28) and M.Pavement or M.Cobblestone
	end
	if riverD < Map.RiverHalf + 8 and h < Map.WaterLevel + 0.5 then
		return M.Salt -- дно и кромка: речная галька (замена материала RiverPebbles)
	end
	if riverD < Map.RiverHalf + 4 and h < 0.4 then
		return M.Sand
	end
	if riverD < Map.RiverHalf and math.abs(z) > Map.HalfZ then
		return M.Rock -- под каскадом у истока
	end
	if laneD < Map.RoadWidth / 2 and ax < Geo.laneEndX(lane) + 2 then
		-- у моста дорога вымощена тем же камнем, что и съезд, и постепенно переходит в грунт
		local fromBridge = riverD - (Map.RiverHalf + 9)
		if fromBridge < 12 or (fromBridge < 22 and patch > (fromBridge - 12) / 10 - 0.5) then
			return M.Cobblestone
		end
		if ax > Map.PlateauX - 10 then
			return M.Cobblestone
		end
		return (patch > 0.35) and M.Mud or M.Ground
	end
	if h > 60 and slope < 1.3 then
		return M.Snow
	end
	if slope > 1.15 or h > 44 then
		return M.Rock
	end
	if slope > 0.8 and patch > 0 then
		return M.Rock
	end
	if laneD < Map.RoadWidth / 2 + 2.5 and patch > -0.1 and ax < Geo.laneEndX(lane) + 2 then
		return M.Ground -- вытоптанная обочина
	end
	if riverD < Map.RiverHalf + 12 and patch > 0.15 then
		return M.Mud
	end
	if patch > 0.22 then
		return M.LeafyGrass
	end
	return M.Grass
end
TerrainGen.pickMaterial = pickMaterial

-- Лобби — площадь над обрывом за краем карты (Visuals.LobbyCastle) с точкой появления.
-- С поля боя туда не дойти, с площади на поле не выйти; в бой и обратно переносит сервер.
-- Строится первым, сразу при запуске сервера и без пауз: рельеф и модели готовятся долго, а игрок,
-- который зашёл раньше точки появления, вставал бы в центре карты, на поле боя.
-- room — это комната матча (Rooms.isMatchServer): город, замок и рельеф вокруг площади там не нужны.
function TerrainGen.buildLobby(room)
	if workspace:FindFirstChild("LobbySpawn") then
		return
	end
	-- Стандартные плита и точка появления из шаблона Baseplate: на них игрок тоже встал бы на поле боя
	for _, name in ipairs({ "Baseplate", "SpawnLocation" }) do
		local old = workspace:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end
	LobbyCastle.build(workspace, room)
	-- скалы, река и холмы вокруг площади. Рельеф чистим здесь, а не в build(), чтобы не стереть их вместе с шаблоном
	workspace.Terrain:Clear()
	if not room then
		task.spawn(LobbyCity.terrain, LobbyCastle.CENTER)
	end
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "LobbySpawn"
	spawn.Anchored = true
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.CanQuery = false
	spawn.Neutral = true
	spawn.Size = Vector3.new(8, 1, 8)
	spawn.CFrame = LobbyCastle.spawnFrame() -- лицом к палатке торговца
	spawn.Parent = workspace
end

function TerrainGen.build(Geo, Config)
	local Map = Config.Map
	local terrain = workspace.Terrain
	if not workspace:FindFirstChild("LobbySpawn") then
		terrain:Clear() -- с лобби рельеф уже очищен, и вокруг площади лепятся скалы
	end

	local hx = Map.HalfX + Map.TerrainMargin
	local hz = Map.HalfZ + Map.TerrainMargin

	-- Высоты считаем один раз, крутизну берём по соседям
	local nx = math.floor(2 * hx / STEP)
	local nz = math.floor(2 * hz / STEP)
	local heights = table.create(nx * nz)
	local function idx(i, j)
		return (i - 1) * nz + j
	end
	for i = 1, nx do
		local x = -hx + (i - 0.5) * STEP
		for j = 1, nz do
			heights[idx(i, j)] = Geo.heightAt(x, -hz + (j - 0.5) * STEP)
		end
	end

	local count = 0
	for i = 1, nx do
		local x = -hx + (i - 0.5) * STEP
		for j = 1, nz do
			local z = -hz + (j - 0.5) * STEP
			local h = heights[idx(i, j)]
			local slope = 0
			if i > 1 then
				slope = math.max(slope, math.abs(h - heights[idx(i - 1, j)]))
			end
			if i < nx then
				slope = math.max(slope, math.abs(h - heights[idx(i + 1, j)]))
			end
			if j > 1 then
				slope = math.max(slope, math.abs(h - heights[idx(i, j - 1)]))
			end
			if j < nz then
				slope = math.max(slope, math.abs(h - heights[idx(i, j + 1)]))
			end
			slope /= STEP
			local material = pickMaterial(Geo, Map, x, z, h, slope)
			if Geo.isWaterCell(x, z, h) then
				-- вода только в клетках русла ниже её уровня: на плоский берег у мостов она не затекает
				terrain:FillBlock(
					CFrame.new(x, (Map.WaterLevel + BOTTOM) / 2, z),
					Vector3.new(STEP, Map.WaterLevel - BOTTOM, STEP),
					Enum.Material.Water
				)
			end
			terrain:FillBlock(CFrame.new(x, (h + BOTTOM) / 2, z), Vector3.new(STEP, h - BOTTOM, STEP), material)
			count += 1
			if count % 1200 == 0 then
				task.wait() -- не подвешиваем сервер на старте
			end
		end
	end

	-- Вода прозрачная и гладкая: видно гальку, а цвет глубины, блики, струи и пену кладёт сверху клиент (Water).
	-- Волны рельефа выключены: они протыкали бы эти картинки. На слабой графике движок рисует воду непрозрачной,
	-- тогда виден WaterColor.
	try(function()
		terrain.WaterColor = Color3.fromRGB(44, 140, 150)
		terrain.WaterTransparency = 0.85
		terrain.WaterReflectance = 0.12
		terrain.WaterWaveSize = 0
		terrain.WaterWaveSpeed = 0
	end)
	try(function()
		local MaterialService = game:GetService("MaterialService")
		if MaterialService:FindFirstChild("RiverPebbles") then
			MaterialService:SetBaseMaterialOverride(Enum.Material.Salt, "RiverPebbles")
			terrain:SetMaterialColor(Enum.Material.Salt, Color3.fromRGB(240, 236, 226)) -- галька уже цветная
		else
			terrain:SetMaterialColor(Enum.Material.Salt, Color3.fromRGB(150, 138, 108))
		end
	end)
	try(function()
		terrain:SetMaterialColor(Enum.Material.Grass, Color3.fromRGB(86, 118, 54))
		terrain:SetMaterialColor(Enum.Material.LeafyGrass, Color3.fromRGB(74, 104, 50))
		terrain:SetMaterialColor(Enum.Material.Ground, Color3.fromRGB(112, 92, 68))
		terrain:SetMaterialColor(Enum.Material.Mud, Color3.fromRGB(84, 68, 52))
		terrain:SetMaterialColor(Enum.Material.Limestone, Color3.fromRGB(142, 140, 134)) -- скала под замком: обычный известняк персиковый, на закате становился оранжевым
	end)
	try(function()
		(terrain :: any).Decoration = true -- живая трава на материале Grass, если движок разрешает включать её из скрипта
	end)

	-- Невидимые стены по краю поля: за горы уйти нельзя
	local border = Instance.new("Folder")
	border.Name = "Border"
	border.Parent = workspace
	local bx, bz = Map.HalfX + 26, Map.HalfZ + 26
	local function wall(size, pos)
		local p = Instance.new("Part")
		p.Name = "BorderWall"
		p.Anchored = true
		p.Transparency = 1
		p.CanQuery = false
		p.CastShadow = false
		p.Size = size
		p.CFrame = CFrame.new(pos)
		p.Parent = border
	end
	wall(Vector3.new(2, 400, 2 * bz), Vector3.new(-bx, 100, 0))
	wall(Vector3.new(2, 400, 2 * bz), Vector3.new(bx, 100, 0))
	wall(Vector3.new(2 * bx, 400, 2), Vector3.new(0, 100, -bz))
	wall(Vector3.new(2 * bx, 400, 2), Vector3.new(0, 100, bz))
end

-- Закатный свет: низкое солнце, длинные тени, тёплая дымка вдали. Все числа — Config.Graphics.Light.
function TerrainGen.applyLighting()
	local light = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Config")).Graphics.Light
	Lighting.ClockTime = light.ClockTime
	Lighting.GeographicLatitude = 38
	Lighting.Brightness = light.Brightness
	Lighting.Ambient = Color3.fromRGB(table.unpack(light.Ambient))
	Lighting.OutdoorAmbient = Color3.fromRGB(table.unpack(light.OutdoorAmbient))
	Lighting.ColorShift_Top = Color3.fromRGB(255, 226, 184)
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.25
	Lighting.EnvironmentDiffuseScale = 1
	Lighting.EnvironmentSpecularScale = 1
	Lighting.ExposureCompensation = light.Exposure

	local function effect(className, name)
		local e = Lighting:FindFirstChild(name)
		if not e then
			e = Instance.new(className)
			e.Name = name
			e.Parent = Lighting
		end
		return e
	end

	-- небо одинаковое со всех сторон, поэтому швов и «неправильной» стороны нет; солнце рисует сам движок
	try(function()
		if light.Sky then
			local sky = effect("Sky", "BaseWarsSky")
			local side = "rbxassetid://" .. light.Sky.side
			for _, face in ipairs({ "SkyboxFt", "SkyboxBk", "SkyboxLf", "SkyboxRt" }) do
				sky[face] = side
			end
			sky.SkyboxUp = "rbxassetid://" .. light.Sky.up
			sky.SkyboxDn = "rbxassetid://" .. light.Sky.down
			sky.SunAngularSize = 16
			sky.StarCount = 0
		end
	end)
	try(function()
		local atmosphere = effect("Atmosphere", "BaseWarsAtmosphere")
		atmosphere.Density = light.AtmosphereDensity
		atmosphere.Offset = 0.2
		atmosphere.Color = Color3.fromRGB(226, 204, 184)
		atmosphere.Decay = Color3.fromRGB(196, 132, 96)
		atmosphere.Glare = 0.3
		atmosphere.Haze = light.AtmosphereHaze
	end)
	try(function()
		local cc = effect("ColorCorrectionEffect", "BaseWarsColor")
		cc.Saturation = light.Saturation
		cc.Contrast = light.Contrast
		cc.TintColor = Color3.fromRGB(table.unpack(light.Tint))
	end)
	try(function()
		local bloom = effect("BloomEffect", "BaseWarsBloom")
		bloom.Intensity = light.Bloom
		bloom.Size = light.BloomSize
		bloom.Threshold = light.BloomThreshold
	end)
	try(function()
		local rays = effect("SunRaysEffect", "BaseWarsSunRays")
		rays.Intensity = light.SunRays
		rays.Spread = 0.7
	end)
	try(function()
		local terrain = workspace.Terrain
		if not terrain:FindFirstChild("BaseWarsClouds") then
			local clouds = Instance.new("Clouds")
			clouds.Name = "BaseWarsClouds"
			clouds.Cover = 0.55
			clouds.Density = 0.6
			clouds.Color = Color3.fromRGB(255, 232, 214)
			clouds.Parent = terrain
		end
	end)
end

return TerrainGen
