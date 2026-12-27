-- ModuleScript "Visuals" -> ServerScriptService.Server
-- Вся графика игры. Сервер вызывает только эти функции, логика боя про графику не знает.
--   Kit        — палитра, материалы, «кисти» для сборки моделей
--   TerrainGen — рельеф, вода, свет
--   Nature     — деревья, камни, цветы, камыш (траву рисует клиент, Grass)
--   Roads      — мосты, изгороди, фонари, указатели, лагерные мелочи вдоль дорог
--   Camps      — обстановка лесных лагерей: стога, рунные камни, логова
--   Castle     — стены, ворота, Цитадель с крышей-штабом, казарма, башни линий
--   Units      — модели юнитов четырёх классов и четырёх рангов
--   RaceStyles — вид каждой расы: палитра, материалы, свои модели юнитов
--   HDModels   — готовые HD-модели из ServerStorage.HDModels вместо моделей из деталей

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Geo = require(Shared:WaitForChild("MapGeo")).new(Config)

local Kit = require(script.Kit)
local Cosmetics = require(script.Parent:WaitForChild("Cosmetics")) -- парадный облик бойцов (награды между матчами)
local TerrainGen = require(script.TerrainGen)
local LobbyCastle = require(script.LobbyCastle)
local Nature = require(script.Nature)
local Roads = require(script.Roads)
local Landmarks = require(script.Landmarks)
local Camps = require(script.Camps)
local Castle = require(script.Castle)
local Units = require(script.Units)
local HDModels = require(script.HDModels)
local Furnish = require(script.Furnish)
local UnitSkeleton = require(Shared:WaitForChild("UnitSkeleton"))
local RaceStyles = require(script.RaceStyles)
local Races = require(Shared:WaitForChild("Races"))
local GrassRules = require(Shared:WaitForChild("GrassRules")) -- центры кэмпов
local HomeRules = require(Shared:WaitForChild("HomeBaseRules"))
local Homes = require(script.Homes) -- локации своей базы по расам

local Map = Config.Map

local Visuals = {}
Visuals.TeamColors = Kit.Team
Visuals.Geo = Geo
Visuals.Landmarks = Landmarks
Visuals.Camps = Camps
Visuals.Homes = Homes

local gateFrames = { {}, {} } -- gateFrames[side][lane] = CFrame проёма ворот
local worldFolder = nil
local castleModels = { nil, nil } -- статичный замок каждой стороны
local castleRace = { nil, nil } -- раса, под которую он сейчас построен

-- Раса каждой стороны в текущем матче
Visuals.sideRace = { Races.Default, Races.Default }
-- Парадный облик бойцов стороны (награда между матчами): флажок на спине. Ставит BattleServer на матч.
Visuals.sideParade = { false, false }

local function styleOf(side)
	return RaceStyles.get(Visuals.sideRace[side])
end

local function facingOf(side)
	return side == 1 and 1 or -1
end

-- Площадь лобби с точкой появления: зовётся самым первым, до мира и до входа игроков
function Visuals.buildLobby(room)
	TerrainGen.applyLighting() -- раньше всего: мир строится до 20 секунд, а свет нужен первому вошедшему сразу
	TerrainGen.buildLobby(room)
end
Visuals.inLobby = LobbyCastle.contains
Visuals.fellFromLobby = LobbyCastle.fellFrom
Visuals.lobbyPortal = LobbyCastle.portal -- завеса портала "home" / "trials": к ней крепится кнопка «Войти»
Visuals.lobbyStatueFrame = LobbyCastle.statueFrame

-- Строит мир один раз на запуск сервера: рельеф, вода, свет, природа, дороги и стены замков.
-- options.nature = false пропускает растительность (для быстрых проверок).
-- Строит с паузами (Kit.slowly): на слабом сервере всё сразу не укладывается в срок, после которого Roblox обрывает скрипт
function Visuals.buildWorld(options)
	local ok, result = pcall(Kit.slowly, Visuals.buildWorldNow, options)
	if not ok then
		Visuals.worldFailed = tostring(result)
		error(result, 0)
	end
	return result
end

-- Ждёт, пока мир построится. false — стройка упала: лобби, своя база и Арена работают и без карты боя
function Visuals.waitWorld()
	while not Visuals.worldBuilt and not Visuals.worldFailed do
		task.wait(0.5)
	end
	return Visuals.worldBuilt == true
end

function Visuals.buildWorldNow(options)
	options = options or {}
	Visuals.buildLobby() -- если ещё не построено
	HDModels.loadAssets() -- модели из облака (Shared.HDAssets) → ServerStorage.HDModels
	local world = Instance.new("Folder")
	world.Name = "World"
	world.Parent = workspace
	TerrainGen.build(Geo, Config)
	local sites = Landmarks.sites(Geo, Config)
	Kit.rest()
	local campSites = Camps.sites(Geo, Config, sites)
	Kit.rest()
	if options.nature ~= false then
		local clearings = table.clone(sites)
		table.move(campSites, 1, #campSites, #clearings + 1, clearings)
		-- на аренах кэмпов деревья и валуны не растут: они мешали бою и видеть метки ударов
		for _, camp in ipairs(GrassRules.camps(Config)) do
			table.insert(clearings, { x = camp.x, z = camp.z, r = 14 })
		end
		Nature.scatter(world, Geo, Config, clearings)
	end
	Roads.build(world, Geo, Config)
	Landmarks.build(world, Geo, Config, sites)
	Camps.build(world, Geo, campSites)
	worldFolder = world
	for side = 1, 2 do
		Visuals.buildCastle(side)
		local c = Visuals.citadelFrame(side)
		Castle.roofBarrier(world, c, side)
	end
	Kit.trimShadows(world, Config.Graphics and Config.Graphics.ShadowMinSize or 3)
	Visuals.worldBuilt = true -- своя база игрока (HomeBase) ждёт этого: HD-модели уже загружены
	return world
end

-- Строит (или перестраивает) стены, ворота и двор замка стороны под её расу.
-- Если замок уже стоит в нужной расе, ничего не делает.
function Visuals.buildCastle(side)
	local race = Visuals.sideRace[side]
	if not worldFolder or (castleModels[side] and castleRace[side] == race) then
		return
	end
	local holder = Instance.new("Folder") -- прежний замок стоит, пока новый не готов: стройка идёт с паузами
	gateFrames[side] = Kit.withStyleSlowly(styleOf(side), Castle.buildStatic, holder, side, Geo, Config)
	if castleModels[side] then
		castleModels[side]:Destroy()
	end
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
		Kit.slowly(Visuals.buildCastle, side)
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
				local root = Kit.withStyle(styleOf(side), Castle.buildGate, parent, cf, Map.GateWidth, side, Map.GateHeight)
				local lift = Map.GateHeight - 0.6 -- низ поднятой решётки остаётся виден под перемычкой
				local open = root.CFrame * CFrame.new(0, lift, 0)
				-- По этим меткам клиент открывает свои ворота перед своим игроком (GateDoors.client.lua)
				local model = root.Parent
				model:SetAttribute("Side", side)
				model:SetAttribute("Lane", lane)
				model:SetAttribute("ClosedCFrame", root.CFrame)
				model:SetAttribute("OpenCFrame", open)
				-- секции выше нижней поднимаются меньше: в открытых воротах все стоят друг за другом
				for _, name in ipairs({ "Middle", "Upper" }) do
					local part = model:FindFirstChild(name)
					part:SetAttribute("ClosedCFrame", part.CFrame)
					part:SetAttribute("OpenCFrame", part.CFrame * CFrame.new(0, lift - (part.Position.Y - root.Position.Y), 0))
				end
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
		groundY = e.y or Map.BaseHeight -- e.y: замок своей базы стоит на высоте её локации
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
	if e.facing then
		origin = CFrame.lookAt(ground, ground + e.facing) -- своя база: замок стоит не вдоль карты
	end
	local rng = Random.new(math.floor(e.x * 13 + e.z * 7) + 500)
	local race = e.race or Visuals.sideRace[e.side] -- e.race: своя база игрока строит постройку своей расы
	-- новая казарма расы зовётся Garrison: шаблон Barracks из файла Studio остаётся запасным
	local hd = e.btype == "Barracks" and HDModels.find(race, "Garrison") or HDModels.find(race, e.btype)
	local interior = hd and (Furnish.hall(race, e.btype, e.side, e.home) or HDModels.find(race, e.btype .. "_Interior"))
	local look = e.home and race .. "_" .. e.btype or nil -- на своей базе у здания есть облики
	Kit.withStyle(e.race and RaceStyles.get(e.race) or styleOf(e.side), function()
		if e.btype == "Citadel" then
			-- у Цитадели HD-модель заменяет только корпус: крыша-штаб со столом, парапетом и лестницей остаётся общей
			local body = hd and function()
				local ok = HDModels.building(hd, model, origin, { e.size[1], Castle.RoofY - 2, e.size[3] }, e.side, interior,
					{ roof = Castle.RoofY - 2, look = look })
				if ok and hd.Name == "Midnight_Citadel" then
					Castle.neck(Kit.new(model, origin, 1, nil)) -- у этой модели до крыши достают только шпили
				end
				return ok
			end
			Castle.citadel(Kit.new(model, origin, 1, nil), e.side, rng, body)
		elseif hd and HDModels.building(hd, model, origin, e.size, e.side, interior, { look = look }) then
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
	local race = e.race or Visuals.sideRace[e.side] -- e.race: жители своей базы игрока
	local style = e.race and RaceStyles.get(e.race) or styleOf(e.side)
	-- облик по уровню армии (Army.look): модели «Раса_Класс_3» и «Раса_Класс_2»; нет такой — облик попроще
	local hd, look = nil, 1
	if not e.isMilitia then
		for n = e.look or 1, 2, -1 do
			hd = HDModels.find(race, e.class .. "_" .. n)
			if hd then
				look = n
				break
			end
		end
		hd = hd or HDModels.find(race, e.class)
	end
	local root, model
	if hd then
		root, model = Kit.withStyle(style, HDModels.unit, e, rootCFrame, parent, Config, hd, look, race)
	else
		root, model = Kit.withStyle(style, Units.build, e, rootCFrame, parent, Config, style.units)
	end
	if model and root and not e.race and not e.isMilitia and Visuals.sideParade[e.side] then
		pcall(Cosmetics.paradePennant, model, root, e.size[2], e.size[3], Kit.Team[e.side])
	end
	-- клиенту (BattleFX): чей боец, на какой линии и какой он модели — от этого его движения и характер
	if model then
		model:SetAttribute("Kind", UnitSkeleton.kind(race, e.class, look)) -- движения у обликов общие, кроме гигантов со своим телом
		model:SetAttribute("Look", look)
		model:SetAttribute("Side", e.side)
		model:SetAttribute("Lane", e.lane)
	end
	return root, model
end

-- Модели для живых сценок на карточках прокачки (Client/CardStage): бойцы обеих сторон и башни рас матча.
-- Лежат в ReplicatedStorage.CardModels под именами «сторона_класс» и «сторона_класс_облик», клиент берёт копии. Башни из облака может не быть:
-- тогда клиент ставит простую.
function Visuals.buildCardModels()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local old = ReplicatedStorage:FindFirstChild("CardModels")
	if old then
		old:Destroy() -- сначала: если сборка сорвётся, на карточках не останутся расы прошлого матча
	end
	local folder = Instance.new("Folder")
	folder.Name = "CardModels"
	for side = 1, 2 do
		for class, def in pairs(Config.Classes) do
			local size = { def.size[1], def.size[2], def.size[3] }
			-- по модели на каждый облик класса: на карточке стоит тот же боец, что выйдет в бой на этом уровне
			local last = 1
			for _, look in ipairs(Config.Army.looks[class] or {}) do
				last = math.max(last, look)
			end
			for look = 1, last do
				local _, model = Visuals.buildUnit({ class = class, rank = 1, look = look, side = side, lane = 2, size = size }, CFrame.new(), folder)
				if model then
					model.Name = side .. "_" .. class .. (look > 1 and "_" .. look or "")
				end
			end
		end
		local tower = HDModels.actor(tostring(Visuals.sideRace[side]) .. "_Tower", CFrame.new(), { height = 10 })
		if tower then
			tower.Name = side .. "_Tower"
			tower.Parent = folder
		end
	end
	-- по этим числам клиент видит, что набор доехал целиком
	for _, model in ipairs(folder:GetChildren()) do
		model:SetAttribute("Pieces", #model:GetDescendants())
	end
	folder:SetAttribute("Models", #folder:GetChildren())
	folder.Parent = ReplicatedStorage
end

------------------------------------------------------------------
-- Своя база игрока (HomeBase): тот же замок расы, только далеко за краем карты и без врага
------------------------------------------------------------------
-- origin — рамка в центре двора на уровне земли, перед замка смотрит в -Z (как у замка на карте).
-- Строит в parent (модель ещё не в workspace): стены, двор с домами расы, Цитадель и казарму.
-- Возвращает рамки ворот, как Castle.buildStatic.
function Visuals.buildHomeCastle(race, origin, parent)
	local style = RaceStyles.get(race)
	local gates = Kit.withStyle(style, Castle.buildStatic, parent, 1, Geo, Config, origin)
	local castle = parent:FindFirstChild("Castle1")
	if castle then
		castle.Name = "Castle"
	end
	local front = origin.LookVector
	local function place(btype, localZ)
		local p = (origin * CFrame.new(0, 0, localZ)).Position
		local size = Config.Buildings[btype].size
		local e = { btype = btype, side = 1, race = race, x = p.X, y = p.Y, z = p.Z, size = size, facing = front, home = true }
		local ok, err = pcall(Visuals.buildBuilding, e, parent)
		if not ok then
			warn("Своя база: не удалось построить " .. btype .. ": " .. tostring(err))
		end
	end
	place("Citadel", 0)
	place("Barracks", Map.BarracksX - Map.CitadelX)
	-- Ещё три чучела и две мишени: замок на карте рассчитан на три чучела, а жителей на базе до двенадцати
	local extra = Instance.new("Model")
	extra.Name = "Training"
	local k = Kit.new(extra, origin, 1, nil)
	Kit.withStyle(style, function()
		for i = 4, #HomeRules.Dummies do
			local d = HomeRules.Dummies[i]
			Castle.trainingDummy(k.sub(d[1], 0, d[2], 0, 180, 0))
		end
		for i = 3, #HomeRules.Targets do
			local t = HomeRules.Targets[i]
			Castle.archeryTarget(k.sub(t[1], 0, t[2], 0, 180, 0))
		end
	end)
	extra.Parent = parent
	-- На базе нет боя: кнопки стола на крыше и прочие подсказки боя убираем, чтобы интерфейс боя их не нашёл
	for _, d in ipairs(parent:GetDescendants()) do
		if d:IsA("ProximityPrompt") then
			d:Destroy()
		end
	end
	Kit.trimShadows(parent, Config.Graphics and Config.Graphics.ShadowMinSize or 3)
	return gates
end

-- Каменный пол двора: шестиугольник как стены замка, чуть шире стен. Прямоугольник посередине и по два клина с боков:
-- детали не заходят друг в друга, иначе на общей высоте их грани мерцают («кладка рябит», ilias 27.12.2026)
function Visuals.homeFloor(origin, parent)
	local floor = Instance.new("Model")
	floor.Name = "YardFloor"
	local apothem = Map.CastleApothem + 4
	local radius = apothem * 2 / math.sqrt(3)
	local function piece(class, size, cf)
		local p = Instance.new(class)
		p.Name = "Floor"
		p.Anchored = true
		p.Material = Enum.Material.Cobblestone
		p.Color = Color3.fromRGB(126, 120, 110)
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.CastShadow = false
		p.Size = size
		p.CFrame = origin * cf
		p.Parent = floor
	end
	piece("Part", Vector3.new(radius, 2, apothem * 2), CFrame.new(0, -1, 0))
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			-- клин лежит на боку (толщина вдоль его X), прямой угол у середины боковой грани прямоугольника
			local out, along = Vector3.new(sx, 0, 0), Vector3.new(0, 0, -sz)
			piece("WedgePart", Vector3.new(2, apothem, radius / 2),
				CFrame.fromMatrix(Vector3.new(sx * radius * 0.75, -1, sz * apothem / 2), (-along):Cross(-out), -along, -out))
		end
	end
	floor.Parent = parent
end

-- Замок расы в середине её локации (Homes). Пол лежит раньше стен: дома и Цитадель ищут его лучом
function Homes.castle(race, origin, parent)
	local holder = Instance.new("Model")
	holder.Name = "CastleYard"
	holder.Parent = parent
	Visuals.homeFloor(origin, holder)
	Visuals.buildHomeCastle(race, origin, holder)
	return holder
end

-- Пол базы: травяное плато из рельефа вокруг замка, деревья по краю и невидимые стены, чтобы не упасть.
-- Рельеф живёт отдельно от моделей, поэтому возвращаем две функции: убрать его и положить снова.
function Visuals.buildHomeGround(origin, parent)
	local size = HomeRules.PLATE
	local terrain = workspace.Terrain
	local y = origin.Position.Y
	-- Рельеф Roblox лежит вокселями по 4 стада: верх на 10 — это половина вокселя 8..12, и его сглаженная
	-- поверхность внутри замка местами выходила выше пола домов и комнат (дома «проваливались»).
	-- Поэтому внутри стен земли из рельефа нет: рельеф там кончается ровно на границе вокселя (y − 2 = 8),
	-- а сверху лежит каменный пол из деталей с верхом точно на y. Снаружи стен трава поднимается до y.
	local function paint()
		terrain:FillBlock(CFrame.new(origin.Position.X, y - 8, origin.Position.Z), Vector3.new(size, 12, size), Enum.Material.Grass)
		terrain:FillBlock(CFrame.new(origin.Position.X, y - 1, origin.Position.Z), Vector3.new(size, 2, size), Enum.Material.Grass)
		pcall(function()
			terrain:FillCylinder(CFrame.new(origin.Position.X, y + 2, origin.Position.Z), 8, Map.CastleRadius + 6, Enum.Material.Air)
		end)
	end
	paint()
	Visuals.homeFloor(origin, parent)
	-- по краям плато деревья: из двора за стенами виден лес, а не пустота (по 7 на сторону)
	local rng = Random.new(77)
	local trees = Instance.new("Model")
	trees.Name = "Trees"
	local half = size / 2
	for edge = 0, 3 do
		for i = 0, 6 do
			local along = (i - 3) * (size - 40) / 6 + rng:NextNumber(-6, 6)
			local inward = half - rng:NextNumber(12, 30)
			local x, z = along, inward
			if edge == 1 then
				x, z = along, -inward
			elseif edge == 2 then
				x, z = inward, along
			elseif edge == 3 then
				x, z = -inward, along
			end
			local k = Kit.new(trees, origin * CFrame.new(x, 0, z) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0),
				rng:NextNumber(0.9, 1.3), nil)
			local look = Random.new(rng:NextInteger(1, 1000000000)) -- вид дерева не сдвигает места остальных, как в Nature.scatter
			if (i + edge) % 3 == 0 then
				Nature.oak(k, look)
			else
				Nature.pine(k, look)
			end
		end
	end
	Kit.trimShadows(trees, Config.Graphics and Config.Graphics.ShadowMinSize or 3)
	trees.Parent = parent
	local walls = Instance.new("Folder")
	walls.Name = "Edge"
	for _, w in ipairs({ { 0, -half, size, 2 }, { 0, half, size, 2 }, { -half, 0, 2, size }, { half, 0, 2, size } }) do
		local p = Instance.new("Part")
		p.Anchored = true
		p.Transparency = 1
		p.CanQuery = false
		p.CastShadow = false
		p.Size = Vector3.new(w[3], 120, w[4])
		p.CFrame = origin * CFrame.new(w[1], 50, w[2])
		p.Parent = walls
	end
	walls.Parent = parent
	return function()
		terrain:FillBlock(CFrame.new(origin.Position.X, y - 4, origin.Position.Z), Vector3.new(size + 4, 20, size + 4), Enum.Material.Air)
	end, paint
end

-- Житель базы: модель бойца расы race класса class ранга rank. cf — рамка на земле, лицом куда смотрит.
-- Модель стоит, как её поставили; ходит и бьёт чучело её клиент (HomeResidents.client.lua).
function Visuals.buildResident(race, class, rank, cf, parent)
	local cls = Config.Classes[class]
	local scale = 1 + Config.RankScale * (rank - 1)
	local size = { cls.size[1] * scale, cls.size[2] * scale, cls.size[3] * scale }
	local e = { class = class, rank = rank, side = 1, race = race, size = size, lane = 0 }
	local root, model = Visuals.buildUnit(e, cf * CFrame.new(0, size[2] / 2, 0), parent)
	return root, model
end

return Visuals
