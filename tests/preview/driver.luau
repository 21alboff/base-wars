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

-- порталы лобби: настоящий клиентский скрипт LobbyPortals на настоящей площади
if SCENARIO == "portals" then
	local hero = Instance.new("Player")
	local pg = Instance.new("Folder")
	pg.Name, pg.Parent = "PlayerGui", hero
	rawset(game:GetService("Players"), "LocalPlayer", hero)
	__CACHE.UiFit = { compact = function() return false end, onResize = function(_, f) f() end }
	local LiteMode, Castle = require("LiteMode"), require("LobbyCastle")
	LiteMode.set(false)
	local now = 100
	os = setmetatable({ clock = function() return now end }, { __index = os })
	local model = Castle.build(workspace)
	local cam = Instance.new("Camera")
	workspace.CurrentCamera = cam
	local stand = Castle.CENTER + Vector3.new(0, 10, 0)
	cam.CFrame = CFrame.lookAt(stand, stand + Vector3.new(60, 0, 0))
	require("LobbyPortals")
	local tick = game:GetService("RunService").RenderStepped
	local function run(sec)
		now += sec
		tick:__fire(sec)
	end
	local function worlds()
		local list = {}
		for _, d in ipairs(model:GetDescendants()) do
			if d.Name == "PortalWorld" then
				list[d.Parent:GetAttribute("Scene")] = d
			end
		end
		return list
	end
	local function count(list)
		local n = 0
		for _ in pairs(list) do
			n += 1
		end
		return n
	end
	run(1)
	local all = worlds()
	assert(count(all) == 7, "порталов с картинкой: " .. count(all))
	local pics = {}
	for scene, gui in pairs(all) do
		local plate = gui.Parent
		assert(plate.Transparency == 0 and plate.CFrame.LookVector:Dot((Castle.CENTER - plate.Position).Unit) > 0.98, scene .. ": плита лицом не к площади")
		local far = gui:FindFirstChild("far")
		assert(not pics[far.Image], "одна картинка на два портала")
		pics[far.Image] = true
	end
	assert(Castle.portal("home").Transparency == 1 and Castle.portal("trials"), "место входа")
	-- встал правее портала (для смотрящего) — даль уехала вправо сильнее рамки, и наоборот
	local gui = all.duel
	local plate = gui.Parent
	local function shift(side, name)
		local eye = plate.CFrame:PointToWorldSpace(Vector3.new(-side, 0, -20)) -- правая рука зрителя — -X плиты
		cam.CFrame = CFrame.lookAt(eye, plate.Position)
		run(1)
		return gui:FindFirstChild(name).Position.X.Offset
	end
	assert(shift(12, "far") > 60 and shift(-12, "far") < -60, "даль не едет за взглядом")
	assert(math.abs(shift(12, "near")) < 25, "рамка уехала")
	-- край и рябь живут: кадр и размер меняются со временем
	local was = gui:FindFirstChild("Rim").ImageRectOffset
	run(0.15)
	assert(gui:FindFirstChild("Rim").ImageRectOffset ~= was, "край стоит")
	-- спиной к порталам картинка замирает и не тратит время
	cam.CFrame = CFrame.lookAt(stand, stand + Vector3.new(-60, 0, 0))
	run(1)
	was = gui:FindFirstChild("Ring").Size.X.Offset
	run(1)
	assert(gui:FindFirstChild("Ring").Size.X.Offset == was, "портал за спиной считается зря")
	local full = #gui:GetChildren()
	-- лёгкая графика: те же порталы, одна картинка на три слоя, меньше искр, движение есть
	cam.CFrame = CFrame.lookAt(stand, stand + Vector3.new(60, 0, 0))
	LiteMode.set(true)
	run(1)
	all = worlds()
	assert(count(all) == 7, "лёгкая графика: порталов " .. count(all))
	gui = all.duel
	assert(gui:FindFirstChild("far").Image == gui:FindFirstChild("near").Image and #gui:GetChildren() < full, "лёгкая графика не легче")
	was = gui:FindFirstChild("Ring").Size.X.Offset
	run(0.5)
	assert(gui:FindFirstChild("Ring").Size.X.Offset ~= was, "в лёгкой графике портал стоит")
	-- площадь выгрузилась и пришла снова
	model.Parent = nil
	run(1)
	model.Parent = workspace
	workspace.ChildAdded:__fire(model)
	run(1)
	assert(count(worlds()) == 7, "после возвращения площади порталов " .. count(worlds()))
	print("-- порталы: 7 картинок следят за взглядом, лёгкая графика и возвращение площади проверены")
end

-- вода: настоящий клиентский скрипт Water на реке боя и на лобби. water@dump печатает ленты («-- beam») и рельеф
-- («-- land») для tests/preview/water.mjs
if SCENARIO == "water" then
	local hero = Instance.new("Player")
	local gui = Instance.new("Folder")
	gui.Name, gui.Parent = "PlayerGui", hero
	rawset(game:GetService("Players"), "LocalPlayer", hero)
	__CACHE.UiFit = { compact = function() return false end, onResize = function(_, f) f() end }
	NumberSequence = { new = function(a, b) return setmetatable({ a = a, b = b or a }, { __typename = "NumberSequence" }) end }
	local plainTypeof = typeof
	typeof = function(v)
		return type(v) == "table" and rawget(v, "a") and rawget(v, "b") and "NumberSequence" or plainTypeof(v)
	end
	local LiteMode = require("LiteMode")
	LiteMode.set(false)
	local Geo, City = Visuals.Geo, require("LobbyCity")
	local line = City.riverLine()
	local banks = 0
	for _, p in ipairs(line) do
		assert(p.right - p.left > 55 and p.right - p.left < 105, "ширина реки лобби " .. p.right - p.left)
		assert(p.rightBank, "у города берег есть везде")
		banks += p.leftBank and 1 or 0
	end
	assert(#line % 2 == 1 and banks >= 3, "берегов у замка: " .. banks)
	require("TerrainGen").buildLobby(false)
	local cam = Instance.new("Camera")
	cam.CFrame = CFrame.new(0, 20, 0)
	workspace.CurrentCamera = cam
	-- вода рельефа на треть стада ниже расчётной: ленты должны встать по ней
	rawset(workspace, "Raycast", function(_, from)
		return { Material = Enum.Material.Water, Position = Vector3.new(from.X, from.Y - 6.3, from.Z) }
	end)
	-- река лобби далеко от камеры, её замер ждёт: пусть ожидание останавливает только свой поток
	task.spawn = function(f, ...) coroutine.resume(coroutine.create(f), ...) end
	task.wait = coroutine.yield
	require("Water")
	assert(math.abs(workspace.RiverWater.Position.Y - (Config.Map.WaterLevel - 0.3)) < 1e-6, "ленты не встали по воде")
	local beat = game:GetService("RunService").Heartbeat
	local function beams(on)
		local n, names = 0, {}
		for _, d in ipairs(workspace:GetDescendants()) do
			if d.ClassName == "Beam" then
				assert(d.Attachment0 and d.Attachment1 and string.match(d.Texture, "^rbxassetid://%d+$"), d.Name)
				if not on or d.Enabled then
					n += 1
					names[d.Name] = (names[d.Name] or 0) + 1
				end
			end
		end
		return n, names
	end
	for _, d in ipairs(workspace:GetDescendants()) do
		if d.ClassName == "Beam" then
			rawset(d, "SetTextureOffset", function(_, o) assert(o >= 0 and o < 1, "сдвиг картинки") end)
		end
	end
	beat:__fire(1 / 60)
	local all, kinds = beams(false)
	for _, name in ipairs({ "Depth", "Net", "Streaks", "Shore", "Cascade", "Foam", "Rim", "Fall" }) do
		assert(kinds[name], "нет слоя " .. name)
	end
	local full = beams(true)
	LiteMode.set(true)
	beat:__fire(1 / 60)
	local lite, liteKinds = beams(true)
	assert(lite > 10 and lite < full and not liteKinds.Net, "лёгкая графика: " .. lite)
	LiteMode.set(false)
	beat:__fire(1 / 60)
	assert(beams(true) == full, "полная графика вернулась не вся")
	cam.CFrame = CFrame.new(0, 5000, 0)
	beat:__fire(1)
	assert(beams(true) == 0, "вода рисуется издалека")
	if RACE == "dump" then
		for _, d in ipairs(workspace:GetDescendants()) do
			if d.ClassName == "Beam" then
				local function world(a)
					local cf = a.Parent.CFrame * a.CFrame
					local p, x, y = cf.Position, cf.RightVector, cf.UpVector
					return string.format("%.3f,%.3f,%.3f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f", p.X, p.Y, p.Z, x.X, x.Y, x.Z, y.X, y.Y, y.Z)
				end
				print("-- beam|" .. table.concat({ d.Name, string.match(d.Texture, "%d+"), world(d.Attachment0), world(d.Attachment1), d.Width0, d.Width1,
					d.CurveSize0, d.CurveSize1, d.Segments, d.TextureLength, d.Transparency.a, d.Transparency.b }, "|"))
			end
		end
		for _, d in ipairs(workspace.RiverCascade:GetChildren()) do
			if string.match(d.Name, "^Rock") then
				print("-- rock|" .. table.concat({ d.Size.X, d.Size.Y, d.Size.Z, d.CFrame:GetComponents() }, ","))
			end
		end
		local pick = require("TerrainGen").pickMaterial
		for x = -70, 78, 2 do
			local row = {}
			for z = -216, 0, 2 do
				local cx, cz = Geo.cellCenter(x, z)
				local h = Geo.heightAt(cx, cz)
				local slope = math.max(math.abs(Geo.heightAt(cx + 4, cz) - h), math.abs(Geo.heightAt(cx, cz + 4) - h)) / 4
				table.insert(row, string.format("%.2f:%s", Geo.heightAt(x, z), pick(Geo, Config.Map, cx, cz, h, slope).Name))
			end
			print("-- land|" .. x .. "|" .. table.concat(row, ","))
		end
	end
	print(string.format("-- вода: лент %d, у реки в полной графике %d, в лёгкой %d", all, full, lite))
	return
end

-- трава поля боя: настоящий клиентский скрипт Grass на настоящем рельефе, герой идёт по лугу.
-- grass@dump печатает пучки вокруг героя (строки «-- tuft»), по ним tests/preview/grass.mjs рисует картинку
if SCENARIO == "grass" then
	local Geo = Visuals.Geo
	local Rules = require("GrassRules")
	local hero = Instance.new("Player")
	local gui = Instance.new("Folder")
	gui.Name, gui.Parent = "PlayerGui", hero
	rawset(game:GetService("Players"), "LocalPlayer", hero)
	__CACHE.UiFit = { compact = function() return false end, onResize = function(_, f) f() end }
	local LiteMode = require("LiteMode")
	LiteMode.set(false)
	local pick = require("TerrainGen").pickMaterial
	local function slope(x, z)
		local h = Geo.heightAt(x, z)
		return math.max(math.abs(Geo.heightAt(x + 4, z) - h), math.abs(Geo.heightAt(x - 4, z) - h),
			math.abs(Geo.heightAt(x, z + 4) - h), math.abs(Geo.heightAt(x, z - 4) - h)) / 4
	end
	local function material(x, z)
		local cx, cz = Geo.cellCenter(x, z)
		if Geo.isWet(x, z) then
			return Enum.Material.Water
		end
		return pick(Geo, Config.Map, cx, cz, Geo.heightAt(cx, cz), slope(cx, cz))
	end
	local rays = 0
	rawset(workspace, "Raycast", function(_, from)
		rays += 1
		local x, z = from.X, from.Z
		local n = Vector3.new(Geo.heightAt(x - 1, z) - Geo.heightAt(x + 1, z), 2, Geo.heightAt(x, z - 1) - Geo.heightAt(x, z + 1)).Unit
		return { Instance = workspace.Terrain, Material = material(x, z), Normal = n, Position = Vector3.new(x, Geo.heightAt(x, z), z) }
	end)
	local models = Instance.new("Folder")
	models.Name = "GrassModels"
	models.Parent = game:GetService("ReplicatedStorage")
	local MESH = { Meadow_Grass = Vector3.new(3.062, 2.016, 3.318), Meadow_Flowers = Vector3.new(4.237, 1.899, 3.753), Meadow_Tall = Vector3.new(2.217, 2.1, 3.039) }
	for name, size in pairs(MESH) do
		local t = Instance.new("MeshPart")
		t.Name, t.Size, t.Parent = name, size, models
		local skin = Instance.new("SurfaceAppearance")
		skin.Name, skin.Parent = "Skin", t
		-- на поле приходим с запасными шаблонами: облако опоздало. На картинке для grass.mjs сразу облачные
		t:SetAttribute("Cloud", RACE == "dump" or nil)
	end
	local clock = os
	if RACE ~= "dump" then
		local now = 0 -- ожидание облака проходит сразу
		os = setmetatable({ clock = function()
			now += 1
			return now
		end }, { __index = clock })
	end
	local cam = Instance.new("Camera")
	cam.CFrame = CFrame.lookAt(Vector3.new(-100, 40, 60), Vector3.new(-60, 30, 60))
	workspace.CurrentCamera = cam
	local character = Instance.new("Model")
	local root = Instance.new("Part")
	root.Name, root.Size, root.Parent = "HumanoidRootPart", Vector3.new(2, 2, 1), character
	Instance.new("Humanoid").Parent = character
	character.Parent = workspace
	hero.Character = character
	local function stand(x, z, lift)
		root.CFrame = CFrame.new(x, Geo.heightAt(x, z) + 3 + (lift or 0), z)
	end
	local X0, X1, Z = -108, -86, 88 -- ровный луг без скал
	stand(X0, Z)
	require("Grass")
	os = clock
	local beat = game:GetService("RunService").Heartbeat
	local folder = workspace:FindFirstChild("Grass")
	local worst = 0
	local function step(seconds, fps)
		fps = fps or 60
		for _ = 1, math.floor(seconds * fps + 0.5) do
			local t0 = os.clock()
			beat:__fire(1 / fps)
			worst = math.max(worst, os.clock() - t0)
		end
	end
	local camps = Rules.camps(Config)
	local function shown()
		local list = {}
		for _, p in ipairs(folder:GetChildren()) do
			if p.CFrame.Position.Y > -100 then
				table.insert(list, p)
			end
		end
		return list
	end
	step(3)
	-- облачные кочки приехали позже: сервер уничтожил запасные, картинка пришла чуть позже самой кочки
	if RACE ~= "dump" then
		local before, skins = #shown(), {}
		for name, size in pairs(MESH) do
			models:FindFirstChild(name):Destroy()
			local t = Instance.new("MeshPart")
			t.Name, t.Size, t.Parent = name, size * 2, models
			t:SetAttribute("Cloud", true)
			t:SetAttribute("Late", true)
			skins[name] = t
		end
		step(2)
		for _, t in pairs(skins) do
			local skin = Instance.new("SurfaceAppearance")
			skin.Name, skin.Parent = "Skin", t
		end
		step(3)
		for _, p in ipairs(folder:GetChildren()) do
			assert(p:GetAttribute("Late") and p:FindFirstChild("Skin"), "пучок остался плоской карточкой: " .. p.Name)
		end
		assert(math.abs(#shown() - before) < before * 0.05, "после подмены кочек пучков " .. #shown() .. " вместо " .. before)
	end
	local full = shown()
	assert(#full > 900 and #full < 3600, "пучков на поле: " .. #full)
	-- край травы не виден: в каждом кольце до дальнего яруса луг закрыт не реже, чем под ногами
	local groundCover = 0 -- сколько площади под ногами закрыто
	local function cover(limit)
		local most = 0
		local cfg = LiteMode.get("Grass")
		local far = cfg.Far[#cfg.Far]
		local base
		for r = 8, limit or far.To - far.Fade, 8 do
			local green, land = 0, 0
			for _, p in ipairs(shown()) do
				local at = p.CFrame.Position
				local d = math.sqrt((at.X - root.Position.X) ^ 2 + (at.Z - root.Position.Z) ^ 2)
				if d >= r - 8 and d < r + 8 then
					green += p.Size.X * p.Size.Z * math.clamp((at.Y + p.Size.Y / 2 - Geo.heightAt(at.X, at.Z)) / 1.5, 0, 1)
				end
			end
			for a = 0, 119 do
				local x, z = root.Position.X + math.cos(a * math.pi / 60) * r, root.Position.Z + math.sin(a * math.pi / 60) * r
				local m = material(x, z)
				if (m == Enum.Material.Grass or m == Enum.Material.LeafyGrass) and slope(x, z) < 0.8 then
					land += 1 / 120
				end
			end
			local share = green / (math.pi * ((r + 8) ^ 2 - (r - 8) ^ 2) * math.max(land, 0.05))
			if not base then
				base, groundCover = share, share
			end
			if land > 0.25 then
				assert(share > base * 0.3, string.format("на %d стадах трава редеет: %.2f против %.2f под ногами", r, share, base))
				most = r
			end
		end
		return most
	end
	local reach = cover()
	assert(reach > 150, "трава видна только на " .. reach)
	for _, p in ipairs(full) do
		local at = p.CFrame.Position
		assert(at.X == at.X and at.Y == at.Y, "положение пучка не число")
		local laneD, lane = Geo.laneDist(at.X, at.Z)
		local wide = p.Size.X > 6
		assert(laneD > (wide and p.Size.X * 0.35 or 1) or math.abs(at.X) > Geo.laneEndX(lane), "трава на дороге")
		assert(not Geo.isWet(at.X, at.Z), "трава в воде")
		for _, c in ipairs(camps) do
			assert((at.X - c.x) ^ 2 + (at.Z - c.z) ^ 2 > (Rules.CampClear - 1.5) ^ 2, "трава на арене кэмпа")
		end
	end
	-- герой пробегает: по следу трава лежит, в стороне стоит
	for i = 0, 72 do
		stand(X0 + (X1 - X0) * i / 72, Z)
		step(1 / 60)
	end
	local function pressed()
		local down, side = 0, 0
		for _, p in ipairs(shown()) do
			local at = p.CFrame.Position
			local kind = p.Size.Y
			if at.X > X0 + 4 and at.X < X1 + 1 then
				if math.abs(at.Z - Z) < 1.2 and kind < 1.15 then
					down += 1
				elseif math.abs(at.Z - Z) > 5 and p.CFrame.UpVector.Y < 0.8 then
					side += 1
				end
			end
		end
		return down
	end
	local track = pressed()
	assert(track >= 3, "след не лёг: " .. track)
	if RACE == "dump" then
		for _, p in ipairs(shown()) do
			local cf = { p.CFrame:GetComponents() }
			for i, v in ipairs(cf) do
				cf[i] = string.format("%.3f", v)
			end
			print(string.format("-- tuft|%s|%.3f,%.3f,%.3f|%s", p.Name, p.Size.X, p.Size.Y, p.Size.Z, table.concat(cf, ",")))
		end
		for x = X1 - 260, X1 + 260, 4 do
			local row = {}
			for z = Z - 260, Z + 260, 4 do
				table.insert(row, string.format("%.2f:%s", Geo.heightAt(x, z), tostring(material(x, z)):match("[^%.]+$")))
			end
			print("-- ground|" .. x .. "|" .. table.concat(row, ","))
		end
		print("-- hero|" .. X1 .. "|" .. Z .. "|" .. Geo.heightAt(X1, Z))
		return
	end
	stand(X1, Z - 14)
	step(7)
	assert(pressed() < track, "след не поднялся")
	-- в прыжке над лугом трава не мнётся
	stand(X0 + 2, Z + 20, 12)
	step(1)
	-- идёт по лугу: пучки растут плавно, готовые из ниоткуда не появляются
	local seen, jump = {}, 0
	for i = 0, 240 do
		stand(X0 + 2 + i * 0.3, Z + 20, 12)
		step(1 / 60)
		for _, p in ipairs(folder:GetChildren()) do
			local at = p.CFrame.Position
			local h = at.Y > -100 and math.max(0, at.Y + p.Size.Y / 2 - Geo.heightAt(at.X, at.Z)) or 0
			local was = seen[p]
			if i > 0 and h > 0 then
				local d = math.sqrt((at.X - root.Position.X) ^ 2 + (at.Z - root.Position.Z) ^ 2)
				if d > 20 then -- ближе трава мнётся под ногами
					jump = math.max(jump, h - (was and math.abs(was.X - at.X) < 1.5 and was.h or 0))
				end
			end
			seen[p] = { X = at.X, h = h }
		end
	end
	assert(jump < 0.5, "пучок появился сразу высотой " .. jump)
	-- мало кадров: травы меньше, но даль не пустеет
	local before = #shown()
	step(20, 10)
	local slow = #shown()
	assert(slow < before * 0.75, "при 10 кадрах травы не стало меньше: " .. slow .. " из " .. before)
	-- и луг остаётся сплошным: под ногами, вокруг и вдали
	stand(X0, Z)
	step(3, 10)
	local full0 = groundCover
	local slowReach = cover(112) -- дальше пучки уже плавно сходят на нет
	assert(slowReach >= 104, "при 10 кадрах трава видна только на " .. slowReach)
	assert(groundCover > full0 * 0.8, string.format("при 10 кадрах луг лысеет: %.2f против %.2f", groundCover, full0))
	-- новые пучки не вырастают прямо перед бегущим героем
	local last, close = {}, math.huge -- last: где стояла деталь кадр назад; растущий пучок чуть смещается вдоль склона
	for i = 0, 40 do
		stand(X0 + i * 1.6, Z)
		step(0.1, 10)
		local now = {}
		for _, p in ipairs(shown()) do
			local at = p.CFrame.Position
			now[p] = at
			if i > 0 and p.Size.X < 7 and not (last[p] and (last[p] - at).Magnitude < 2) then
				close = math.min(close, math.sqrt((at.X - root.Position.X) ^ 2 + (at.Z - root.Position.Z) ^ 2))
			end
		end
		last = now
	end
	print(string.format("-- 10 кадров: пучков %d из %d, трава до %d стадов, покрытие %.2f против %.2f, новый мелкий пучок не ближе %.0f", slow, before, slowReach, groundCover, full0, close))
	assert(close >= 20 and close < 60, "при 10 кадрах трава вырастает прямо перед героем: " .. close)
	-- совсем редкие и неровные кадры: трава встаёт с запасом на путь за долгий кадр
	last = {}
	local gone, turn, rough = 0, 0, math.huge
	while gone < 50 do
		local dt = turn % 4 == 3 and 0.6 or 0.1
		turn += 1
		gone += 16 * dt
		stand(X0 + gone, Z)
		beat:__fire(dt)
		local now = {}
		for _, p in ipairs(shown()) do
			local at = p.CFrame.Position
			now[p] = at
			if turn > 8 and p.Size.X < 7 and not (last[p] and (last[p] - at).Magnitude < 4) then
				rough = math.min(rough, math.sqrt((at.X - root.Position.X) ^ 2 + (at.Z - root.Position.Z) ^ 2))
			end
		end
		last = now
	end
	print(string.format("-- рваные кадры: новый мелкий пучок не ближе %.0f", rough))
	assert(rough >= 24 and rough < 60, "при рваных кадрах трава вырастает прямо перед героем: " .. rough)
	stand(X0 + 2, Z + 20, 12)
	step(1, 10)
	local outer = 0
	for _, p in ipairs(shown()) do
		outer += (p.CFrame.Position - root.Position).Magnitude > 120 and 1 or 0
	end
	assert(outer > 50, "при 10 кадрах даль опустела: " .. outer)
	-- частота скачет 60/30: спокойных окон подряд нет, трава не прибавляется; а ровные 60 её возвращают
	local wide = 0
	local function widest()
		wide = 0
		for _, p in ipairs(shown()) do
			wide = math.max(wide, p.Size.X < 7 and p.Size.X or 0)
		end
		return wide
	end
	stand(X0 + 2, Z + 20, 12)
	step(12, 10)
	local low = widest()
	for _ = 1, 6 do
		step(3.1, 60)
		step(3.1, 30)
	end
	assert(widest() == low, "при скачках 60/30 трава меняется: " .. wide .. " против " .. low)
	step(16, 60)
	assert(widest() < low, "при ровных 60 кадрах трава не вернулась")
	-- в лобби травы нет, запас возвращается и новые детали не плодятся
	root.CFrame = CFrame.new(1500, 60, 0)
	step(0.2)
	assert(#shown() == 0, "трава осталась после ухода с поля")
	local made = #folder:GetChildren()
	for i = 0, 300 do
		stand(-130 + i * 0.8, 40)
		step(1 / 60)
	end
	assert(#folder:GetChildren() <= made * 1.5 + 60, "детали травы копятся: " .. #folder:GetChildren())
	-- замок: новый матч или другая раса — трава не помнит прежнюю землю
	do
		local side = Config.Map.CitadelX
		local function inside() -- пучки во дворе левого замка
			local n = 0
			for _, p in ipairs(shown()) do
				local at = p.CFrame.Position
				n += at.X < 0 and Geo.inCastle(at.X, at.Z, 0) and 1 or 0
			end
			return n
		end
		local world, ray, paved = Instance.new("Folder"), rawget(workspace, "Raycast"), false
		world.Name, world.Parent = "World", workspace
		local house = Instance.new("Part")
		rawset(workspace, "Raycast", function(self, from, way, params)
			local hit = ray(self, from, way, params)
			if Geo.inCastle(from.X, from.Z, 4) then
				hit.Material, hit.Normal = Enum.Material.Grass, Vector3.new(0, 1, 0)
				hit.Instance = paved and house or workspace.Terrain
			end
			return hit
		end)
		root.CFrame = CFrame.new(1500, 60, 0)
		step(0.2)
		stand(-side, 0)
		step(3)
		local lawn = inside()
		assert(lawn > 20, "во дворе с лужайкой нет травы: " .. lawn)
		paved = true
		root.CFrame = CFrame.new(1500, 60, 0)
		step(0.2)
		stand(-side, 0)
		step(3)
		assert(inside() == 0, "новый матч: трава внутри чужого здания: " .. inside())
		local function swap(solid)
			paved = solid
			local castle = Instance.new("Model")
			castle.Name, castle.Parent = "Castle1", world
			world.ChildAdded:__fire(castle)
			step(1.5)
		end
		swap(false)
		step(2)
		assert(inside() > lawn * 0.9, "замок сменился при игроке: трава не выросла: " .. inside())
		local function outside() -- дальше от стены: широкий пучок у самой стены край двора задевает по праву
			local n = 0
			for _, p in ipairs(shown()) do
				n += Geo.castleDist(p.CFrame.Position.X, p.CFrame.Position.Z) > 30 and 1 or 0
			end
			return n
		end
		local out = outside()
		swap(true)
		assert(inside() == 0, "замок сменился при игроке: трава внутри здания: " .. inside())
		assert(out > 50 and outside() == out, "при смене замка изменилась трава на поле: " .. outside() .. " из " .. out)
		world:Destroy()
		rawset(workspace, "Raycast", ray)
		print("-- трава у замка: во дворе с лужайкой " .. lawn .. ", после смены замка 0")
	end
	local heavy = #folder:GetChildren()
	LiteMode.set(true)
	stand(X0, Z)
	step(3)
	local lite = #shown()
	assert(lite > 100 and lite < 1000, "лёгкая графика: пучков " .. lite)
	assert(cover() > 90, "лёгкая графика: трава видна кругом")
	assert(#folder:GetChildren() < heavy * 0.7, "лёгкая графика держит старый запас: " .. #folder:GetChildren() .. " из " .. heavy)
	print(string.format("-- трава: на поле %d пучков до %d стадов, в следе легло %d, в лёгкой графике %d, скачок роста %.2f, худший кадр %.1f мс, лучей всего %d", #full, reach, track, lite, jump, worst * 1000, rays))
	return
end

-- castlehd / worldhd: то же, но в ServerStorage.HDModels лежат заготовки на каждое имя из HDAssets
-- (коробка 3 × 5 × 4 далеко в стороне): проверка, что код облачных моделей отрабатывает без ошибок
if SCENARIO == "castlehd" or SCENARIO == "worldhd" then
	local store = Instance.new("Folder")
	store.Name = "HDModels"
	store.Parent = game:GetService("ServerStorage")
	local n = 0
	for name in pairs(require("HDAssets")) do
		local m = Instance.new("Model")
		m.Name = name
		local p = Instance.new("Part")
		p.Size = Vector3.new(3, 5, 4)
		p.CFrame = CFrame.new(500, 40, 500)
		p.Color = Color3.fromRGB(255, 0, 255)
		if string.match(name, "^Green_") then -- растения лежат в файле места одной деталью
			p.Name, p.Parent = name, store
		else
			p.Parent = m
			m.Parent = store
		end
		n += 1
	end
	print("-- заготовок HD: " .. n)
	if SCENARIO == "castlehd" then
		-- Мостовая двора на 2 стада выше расчётной (замер в Studio, c55d350): мелочь на земле стоит на ней,
		-- дома, стены и то, что на стенах, не сдвигаются
		local BASE, REAL = Config.Map.BaseHeight, Config.Map.BaseHeight + 2
		local function low(m)
			local y = math.huge
			for _, p in ipairs(m:GetDescendants()) do
				if p:IsA("BasePart") then
					y = math.min(y, p.Position.Y - p.Size.Y / 2)
				end
			end
			return y
		end
		local function castle(race, ground)
			rawset(workspace, "Raycast", ground and function(_, from, way)
				return from.Y >= ground and from.Y + way.Y <= ground and { Instance = workspace.Terrain, Position = Vector3.new(from.X, ground, from.Z) } or nil
			end or nil)
			local holder = Instance.new("Folder")
			require("Kit").withStyle(require("RaceStyles").get(race), require("Castle").buildStatic, holder, 1, Visuals.Geo, Config)
			rawset(workspace, "Raycast", nil)
			__YARD = holder
			local props, houses, solid = {}, {}, {}
			for _, d in ipairs(holder:GetDescendants()) do
				if d:IsA("Model") and (string.match(d.Name, "^Prop_") or require("HDModels").Decor[d.Name]) and not d:FindFirstAncestor("House") then
					table.insert(props, { d.Name, low(d) })
				elseif d:IsA("Model") and d.Name == "House" then
					table.insert(houses, low(d:FindFirstChild("HD")))
				elseif d:IsA("BasePart") and d.CanCollide and d.Size.Y >= Config.Map.WallHeight and not d:FindFirstAncestor("House") then
					table.insert(solid, d.Position.Y)
				end
			end
			return props, houses, solid
		end
		for _, race in ipairs({ "Kingdom", "Midnight", "Temple", "Pirates" }) do
			local p0, h0, s0 = castle(race, BASE)
			local p1, h1, s1 = castle(race, REAL)
			assert(#p0 == #p1 and #p0 > 20 and #h0 == #h1 and #s0 == #s1 and #s0 > 6, "замок " .. race .. " собран по-разному")
			local up, same = 0, 0
			for i, p in ipairs(p1) do
				local was = p0[i][2] - BASE
				if was < 1.0 then
					up += 1
					assert(p[2] > REAL - 0.6 and p[2] < REAL + 1.0, string.format("%s: %s утоплен или висит: низ %.1f, земля %.1f", race, p[1], p[2], REAL))
				elseif p[2] == p0[i][2] then
					same += 1
				end
			end
			for i, y in ipairs(h1) do
				assert(math.abs(y - REAL) < 0.06, string.format("%s: дом стоит на %.2f, а земля на %.1f", race, y, REAL))
			end
			for i, y in ipairs(s1) do
				assert(math.abs(y - s0[i]) < 0.01, race .. ": сдвинулась стена")
			end
			do -- жаровни и львы у ворот: снаружи привратной башни, не в проходе и не друг в друге (Studio, 6940589)
				local M, half = Config.Map, Config.Buildings.GateTower.size[1] * 1.25 / 2
				local n = {}
				for _, phi in ipairs({ -60, 0, 60 }) do
					local face = CFrame.new(-M.CitadelX, 0, 0) * CFrame.Angles(0, math.rad(-90 - phi), 0) * CFrame.new(0, 0, -M.CastleApothem)
					local seen = {}
					for _, d in ipairs(__YARD:GetDescendants()) do
						local what = d:IsA("Model") and (string.match(d.Name, "_(Brazier)$") or string.match(d.Name, "^Prop_(GuardianLion)")
							or string.match(d.Name, "^Prop_(Chest)") or string.match(d.Name, "^Prop_(Barrel)"))
						local q = what and face:PointToObjectSpace(d:FindFirstChildWhichIsA("BasePart", true).Position)
						if q and q.Z < -4 and q.Z > -20 and math.abs(q.X) < 24 and q.Y < REAL + 8 then
							n[what] = (n[what] or 0) + 1
							local gap = math.max(math.abs(math.abs(q.X) - M.GateTowerSide) - half, math.abs(q.Z + M.GateTowerOut) - half)
							assert(what == "Chest" or what == "Barrel" or gap > 1.3 and math.abs(q.X) > M.GateWidth / 2 + 2, string.format("%s: %s внутри башни ворот или в проходе: x %.1f z %.1f", race, what, q.X, q.Z))
							for _, o in ipairs(seen) do
								local apart = math.sqrt((o[2].X - q.X) ^ 2 + (o[2].Z - q.Z) ^ 2)
								assert(apart > 1.8, string.format("%s: %s и %s у ворот стоят друг в друге (%.1f)", race, what, o[1], apart))
								assert((what ~= "Brazier" and o[1] ~= "Brazier") or apart > 2.8, string.format("%s: %s закрывает жаровню (%.1f)", race, what, apart))
							end
							table.insert(seen, { what, q })
						end
					end
				end
				assert(n.Brazier == 6 and (n.GuardianLion or 0) == (race == "Temple" and 6 or 0),
					string.format("%s: у ворот жаровен %s, львов %s", race, tostring(n.Brazier), tostring(n.GuardianLion)))
			end
			if race == "Pirates" then -- сундук и бочка у ворот не внутри башни (HD-башня шире своей коробки на четверть) и не в проходе
				local M = Config.Map
				local n, half = 0, Config.Buildings.GateTower.size[1] * 1.25 / 2
				for _, d in ipairs(__YARD:GetDescendants()) do
					if d:IsA("Model") and (string.match(d.Name, "^Prop_Chest") or string.match(d.Name, "^Prop_Barrel")) then
						local at = d:FindFirstChildWhichIsA("BasePart").Position - Vector3.new(-M.CitadelX, 0, 0)
						for _, phi in ipairs({ -60, 0, 60 }) do
							local face = CFrame.Angles(0, math.rad(-90 - phi), 0) * CFrame.new(0, 0, -M.CastleApothem)
							local q = face:PointToObjectSpace(at)
							if q.Z < -8 and q.Z > -16 and math.abs(q.X) < 20 then
								n += 1
								assert(q.Z < -M.GateTowerOut - half and math.abs(q.X) > M.GateWidth / 2 + 2, string.format("Pirates: %s у ворот в башне или в проходе: x %.1f z %.1f", d.Name, q.X, q.Z))
							end
						end
					end
				end
				assert(n == 12, "Pirates: у ворот должно быть 12 сундуков и бочек, а их " .. n)
			end
			print(string.format("-- двор %s: на землю поднято %d, на месте %d, домов %d, стен %d", race, up, same, #h1, #s1))
		end
	end
	if SCENARIO == "worldhd" then
		-- То же вдоль дорог и у построек карты: рельеф на 2 стада выше расчётного. Предмет стоит на нём, а на склоне
		-- утоплен не больше перепада под своей подошвой, но не висит
		local Geo = Visuals.Geo
		for _, above in ipairs({ 2, 4.5 }) do -- на крутых косогорах рельеф бывает выше расчётного и на 4 с лишним
			local function real(x, z)
				return Geo.heightAt(x, z) + above
			end
			rawset(workspace, "Raycast", function(_, from, way)
				local y = real(from.X, from.Z)
				return from.Y >= y and from.Y + way.Y <= y and { Instance = workspace.Terrain, Position = Vector3.new(from.X, y, from.Z) } or nil
			end)
			local holder = Instance.new("Folder")
			require("Roads").build(holder, Geo, Config)
			require("Landmarks").build(holder, Geo, Config, Visuals.Landmarks.sites(Geo, Config))
			local camps = Instance.new("Folder")
			Visuals.Camps.build(camps, Geo, Visuals.Camps.sites(Geo, Config, Visuals.Landmarks.sites(Geo, Config)))
			rawset(workspace, "Raycast", nil)
			local dens = 0
			for _, d in ipairs(camps:GetDescendants()) do
				local p = d:IsA("Model") and string.match(d.Name, "^Camp_") and d.Name ~= "Camp_Lintel" and d:FindFirstChildWhichIsA("BasePart")
				if p then -- середина основания у земли: на косогоре не глубже 1,6 с наклоном (отчёт dot 325)
					local foot = (p.CFrame * CFrame.new(0, -p.Size.Y / 2, 0)).Position
					local gap = foot.Y - real(foot.X, foot.Z)
					dens += 1
					assert(gap < 0.8 and gap > -2.2, string.format("%s (%.0f, %.0f) в %.1f от земли", d.Name, foot.X, foot.Z, gap))
				end
			end
			assert(dens > 20, "предметов лагерей: " .. dens)
			print("-- в лагерях на земле: " .. dens)
			local n, feet = {}, {}
			for _, d in ipairs(holder:GetDescendants()) do
				if d.Name == "LampFoot" then
					table.insert(feet, d)
				end
			end
			for _, d in ipairs(holder:GetDescendants()) do
				local kind = d:IsA("Model") and string.match(d.Name, "^Prop_(%a+)")
				local p = d:IsA("Model") and d:FindFirstChildWhichIsA("BasePart")
				local low = p and p.Position.Y - p.Size.Y / 2
				if kind == "LampPost" then
					-- столб стоит точно в точке фонаря (габарит с кронштейном сдвинут на 1,22), под ним тумба, если склон крутой
					local best, l = math.huge, nil
					for _, o in ipairs(Geo.lamps()) do
						local dist = math.sqrt((o.x - p.Position.X) ^ 2 + (o.z - p.Position.Z) ^ 2)
						if dist < best then
							best, l = dist, o
						end
					end
					assert(math.abs(best - 1.22) < 0.02, string.format("столб фонаря (%.0f, %.0f) сдвинут: %.2f", l.x, l.z, best))
					local lo, hi = math.huge, -math.huge
					for _, e in ipairs({ { 1, 1 }, { -1, 1 }, { 1, -1 }, { -1, -1 }, { 0, 0 } }) do
						local y = real(l.x + e[1], l.z + e[2])
						lo, hi = math.min(lo, y), math.max(hi, y)
					end
					local foot = nil
					for _, f in ipairs(feet) do
						if math.abs(f.Position.X - l.x) < 0.02 and math.abs(f.Position.Z - l.z) < 0.02 then
							foot = f
						end
					end
					assert(low > hi - 1.2, string.format("фонарь (%.0f, %.0f) утоплен на %.1f", l.x, l.z, hi - low))
					assert(low < lo + 0.05 or foot, string.format("фонарь (%.0f, %.0f) висит в %.1f без тумбы", l.x, l.z, low - lo))
					if foot then
						n.LampFoot = (n.LampFoot or 0) + 1
						assert(math.abs(foot.Position.Y + foot.Size.Y / 2 - low) < 0.05 and foot.Position.Y - foot.Size.Y / 2 < lo, "тумба фонаря не под столбом или висит")
					end
				elseif kind == "Fence" or kind == "Signpost" or kind == "Milestone" or kind == "Shrine" or kind == "Cart" or kind == "WeaponRack" then
					local gap = low - real(p.Position.X, p.Position.Z)
					assert(gap < 0.05 and gap > -1.6, string.format("%s: низ на %.1f от земли (x %.0f, z %.0f)", d.Name, gap, p.Position.X, p.Position.Z))
				end
				if kind then
					n[kind] = (n[kind] or 0) + 1
				end
			end
			for _, kind in ipairs({ "LampPost", "LampFoot", "Signpost", "Milestone", "Shrine", "Cart", "WeaponRack" }) do
				assert(n[kind], "на карте не нашлось: " .. kind)
				print("-- на земле " .. kind .. ": " .. n[kind])
			end
		end
	end
	SCENARIO = (SCENARIO == "castlehd") and "castle" or "world"
end

if SCENARIO == "world" or SCENARIO == "landmarks" then
	-- Карта строится по частям: на медленном сервере (здесь часы бегут на 5 мс с каждым новым набором деталей) пауза
	-- наступает раньше, чем Roblox оборвёт скрипт, и на паузе палитра обычная, а не расы (Studio, f615692)
	do
		local Kit = require("Kit")
		local realOs, wait, new, C = os, task.wait, Kit.new, table.clone(Kit.C)
		local now, last, pauses, worst = 0, 0, 0, 0
		os = setmetatable({ clock = function()
			return now
		end }, { __index = realOs })
		Kit.new = function(...)
			now += 0.005
			return new(...)
		end
		task.wait = function()
			worst, last, pauses = math.max(worst, now - last), now, pauses + 1
			for name, color in pairs(C) do
				assert(Kit.C[name] == color, "пауза с чужой палитрой: " .. name)
			end
			coroutine.yield()
		end
		local function run(fn, each)
			now, last, pauses, worst = 0, 0, 0, 0
			local co = coroutine.create(fn)
			repeat
				local ok, err = coroutine.resume(co)
				assert(ok, err)
				if each then
					each()
				end
			until coroutine.status(co) == "dead"
			worst = math.max(worst, now - last)
		end
		run(Visuals.buildWorld)
		print(string.format("-- карта построена за %.1f с, пауз %d, без паузы не дольше %.2f с", now, pauses, worst))
		assert(now > 2 and worst < 0.3, "карта строится без пауз")
		-- смена рас между матчами: тоже с паузами, и прежний замок стоит, пока новый не готов (dot 330)
		local world, was = workspace:FindFirstChild("World"), table.clone(Visuals.sideRace)
		run(function()
			Visuals.setRaces("Midnight", "Pirates")
		end, function()
			assert(world:FindFirstChild("Castle1") and world:FindFirstChild("Castle2"), "замок пропал на время перестройки")
		end)
		print(string.format("-- замки перестроены за %.1f с, пауз %d, без паузы не дольше %.2f с", now, pauses, worst))
		assert(pauses > 3 and worst < 0.3, "замки перестраиваются без пауз")
		-- своя палитра внутри постройки с паузами: внутри неё не ждём, цвета не теряются
		local red, green = Color3.new(1, 0, 0), Color3.new(0, 1, 0)
		run(function()
			Kit.slowly(Kit.withStyleSlowly, { palette = { stone = red } }, function()
				Kit.withStyle({ palette = { stone = green } }, function()
					for _ = 1, 40 do
						Kit.new(nil, CFrame.new(), 1, nil)
						assert(Kit.C.stone == green, "вложенная палитра потерялась на паузе")
					end
				end)
				for _ = 1, 40 do
					Kit.new(nil, CFrame.new(), 1, nil)
					assert(Kit.C.stone == red, "палитра постройки потерялась на паузе")
				end
			end)
		end)
		os, task.wait, Kit.new = realOs, wait, new
		Visuals.setRaces(was[1], was[2])
	end
	-- преграды у дорог и в лесу одни и те же, простая стоит модель или подробная (отчёт dot 339): видимое не твёрдое
	do
		local function check(what, build)
			local solids = {}
			for i, detailed in ipairs({ false, true }) do
				local HD, holder = require("HDModels"), Instance.new("Folder")
				local prop = HD.prop
				HD.prop = function()
					return detailed
				end
				build(holder)
				HD.prop = prop
				local n = {}
				for _, p in ipairs(holder:GetDescendants()) do
					if p:IsA("BasePart") and p.CanCollide and string.sub(p.Name, 1, 6) ~= "Green_" then -- у зелени в файле места твёрдость снята (assets/green), у заглушек нет
						assert(p.Transparency == 1 and p.CollisionGroup == "TreeTrunks", what .. ": твёрдая видимая деталь")
						table.insert(n, string.format("%.1f %.1f %.1f", p.Size.X, p.Size.Y, p.Size.Z))
					end
				end
				solids[i] = table.concat(n, "; ")
			end
			assert(solids[1] == solids[2], what .. ": у простой и подробной модели разные преграды: " .. solids[1] .. " / " .. solids[2])
		end
		local Nature, Kit = require("Nature"), require("Kit")
		for _, what in ipairs({ "oak", "pine", "birch", "deadTree", "rocks", "log", "stump" }) do
			check(what, function(holder)
				Nature[what](Kit.new(holder, CFrame.new(0, 0, 0), 1, nil), Random.new(5), what == "rocks")
			end)
		end
	end
	-- лес одинаков, загрузились шаблоны моделей или нет (отчёт dot 349): стволы на тех же местах
	do
		local Nature, HD, Kit = require("Nature"), require("HDModels"), require("Kit")
		local storage = game:GetService("ServerStorage")
		local was, prop = storage:FindFirstChild("HDModels"), HD.prop
		if was then
			was.Parent = nil
		end
		local function forest(greens, props)
			local store = Instance.new("Folder")
			store.Name = "HDModels"
			for _, name in ipairs(greens) do
				local t = Instance.new("Part")
				t.Name, t.Size, t.Parent = "Green_" .. name, Vector3.new(3, 5, 4), store
			end
			store.Parent = storage
			HD.prop = function(_, _, rng)
				if props then
					rng:NextInteger(1, 3)
				end
				return props
			end
			local holder, list, at = Instance.new("Folder"), {}, {}
			Nature.scatter(holder, Visuals.Geo, Config, {})
			for _, p in ipairs(holder:GetDescendants()) do
				if p:IsA("BasePart") and p.CollisionGroup == "TreeTrunks" then
					table.insert(at, p.Position)
					table.insert(list, string.format("%.2f %.2f %.2f %.2f", p.Position.X, p.Position.Y, p.Position.Z, p.Size.X))
				end
			end
			holder:Destroy()
			store:Destroy()
			return list, at
		end
		local full, trunks = forest({ "Olive", "Olive_2", "OliveFar", "Pine", "Pine_2", "PineFar", "Cypress", "CypressFar", "Maquis", "Maquis_2", "Oleander", "MaquisFar", "Lavender", "Flowers" }, true)
		assert(#full > 300, "в лесу мало стволов: " .. #full)
		for what, list in pairs({ ["без шаблонов"] = forest({}, false), ["часть шаблонов"] = forest({ "Olive", "Olive_2", "PineFar" }, true) }) do
			assert(#list == #full, string.format("лес %s: стволов %d, а должно быть %d", what, #list, #full))
			for i, at in ipairs(full) do
				assert(list[i] == at, string.format("лес %s: ствол %d в другом месте: %s / %s", what, i, list[i], at))
			end
		end
		-- стволы не срастаются, а рядом с лагерями одинаковы у обеих сторон (отчёт dot 364). Допуск: деревья чуть наклонены
		local camps, paired = require("GrassRules").camps(Config), 0
		for i, a in ipairs(trunks) do
			local fair, twin = require("CanopyRules").room(a.X, a.Z, camps) < 27, false
			for j, b in ipairs(trunks) do
				assert(i == j or (a.X - b.X) ^ 2 + (a.Z - b.Z) ^ 2 > 5.5 ^ 2, string.format("стволы срослись у (%.0f, %.0f)", a.X, a.Z))
				twin = twin or (a.X + b.X) ^ 2 + (a.Z - b.Z) ^ 2 < 1.5 ^ 2
			end
			assert(twin or not fair, string.format("ствол у лагеря (%.0f, %.0f) только у одной стороны", a.X, a.Z))
			paired += fair and 1 or 0
		end
		assert(paired > 20, "у лагерей почти нет деревьев: " .. paired)
		-- простое дерево из деталей: крона помечена для Canopy, ствол нет
		HD.prop = function()
			return false
		end
		for _, what in ipairs({ "oak", "pine", "birch" }) do
			local holder, crown = Instance.new("Folder"), 0
			Nature[what](Kit.new(holder, CFrame.new(0, 0, 0), 1, nil), Random.new(5))
			for _, p in ipairs(holder:GetDescendants()) do
				if p:IsA("BasePart") then
					local leaf = p.Material == Kit.Mat.Leaf
					assert(p:HasTag("Canopy") == leaf, what .. ": метка кроны стоит не там")
					crown += leaf and 1 or 0
				end
			end
			assert(crown > 3, what .. ": нет кроны")
		end
		HD.prop = prop
		if was then
			was.Parent = storage
		end
		print("-- лес одинаков с шаблонами и без них, стволов: " .. #full)
	end
	-- фонари, знамёна и указатели: не в кроне и не внутри чужих вещей (Studio, b9335ef)
	do
		local posts = Visuals.Geo.roadSigns()
		for _, l in ipairs(Visuals.Geo.lamps()) do
			table.insert(posts, { kind = "lamp", x = l.x, z = l.z })
		end
		local Rules = require("CanopyRules")
		local crowns, nearest = 0, math.huge
		for _, f in ipairs(workspace:FindFirstChild("World"):GetChildren()) do
			for _, p in ipairs((f.Name == "RoadsDecor") and {} or f:GetDescendants()) do
				if p:IsA("BasePart") then
					-- радиус кроны по CanopyRules: у заглушек в превью ширина не настоящая
					local tree = p.Size.Y > 7 and string.match(p.Name, "^Green_(%a-)Far$") or p.Size.Y > 7 and string.match(p.Name, "^Green_(%a+)")
					local size = ({ Olive = { Rules.Radius.oak, 14 }, Pine = { Rules.Radius.pine, 21 }, Cypress = { Rules.Radius.birch, 20 } })[tree or ""]
					local crown = size ~= nil
					crowns += crown and 1 or 0
					local reach = crown and size[1] * p.Size.Y / size[2] or 0
					for _, s in ipairs(posts) do
						local d = math.sqrt((p.Position.X - s.x) ^ 2 + (p.Position.Z - s.z) ^ 2)
						local own = string.match(p.Parent.Name, "^Prop_(%a+)") -- камень и святилище не мешают сами себе и могут быть под кроной
						if s.low and (crown or own == "Milestone" or own == "Shrine") then
							continue
						elseif crown then
							nearest = math.min(nearest, d - reach)
						end
						if crown and d < reach then
							error(string.format("%s (%.0f, %.0f) в кроне %s", s.kind, s.x, s.z, p.Name))
						elseif d < 2 and p.Size.Y > 0.5 and f.Name ~= "Roads" and (string.match(p.Name, "^Green_") or string.match(p.Parent.Name, "^Prop_")) then
							error(string.format("внутри вещи:  %s (%.0f, %.0f): %s/%s/%s в %.1f, %.1f %.1f %.1f", s.kind, s.x, s.z, f.Name, p.Parent.Name, p.Name, d, p.Size.X, p.Size.Y, p.Size.Z))
						end
					end
				end
			end
		end
		print(string.format("-- крон на карте: %d, до ближайшего столба %.1f", crowns, nearest))
	end
	for _, site in ipairs(Visuals.Landmarks.sites(Visuals.Geo, Config)) do
		print(string.format("-- место %s: x=%.0f z=%.0f h=%.1f", site.kind, site.x, site.z, site.h))
	end
	applyRace()
	local _, gates = buildMatch()
	require("GateLift").set(gates[1][1].root.Parent, true)
elseif SCENARIO == "castle" then
	Visuals.buildWorld({ nature = false })
	applyRace()
	local m, gates, folder = buildMatch()
	require("GateLift").set(gates[1][3].root.Parent, true)
	-- поднятая створка не торчит над перемычкой (её верх — WallHeight + 6) и не мешает в проёме
	local lo, hi = math.huge, -math.huge
	for _, name in ipairs({ "Root", "Middle", "Upper" }) do
		local p = gates[1][3].root.Parent:FindFirstChild(name)
		lo, hi = math.min(lo, p.Position.Y - p.Size.Y / 2), math.max(hi, p.Position.Y + p.Size.Y / 2)
	end
	lo, hi = lo - Config.Map.BaseHeight, hi - Config.Map.BaseHeight
	print(string.format("-- ворота открыты: створка от %.1f до %.1f", lo, hi))
	assert(lo >= Config.Map.GateHeight - 0.7 and hi < Config.Map.WallHeight + 6, "поднятая створка торчит над стеной или мешает в проёме")
end
if SCENARIO == "hdreal" then
	local store = Instance.new("Folder")
	store.Name = "HDModels"
	store.Parent = game:GetService("ServerStorage")
	require("HDReal")(store)
	local folder = Instance.new("Folder")
	folder.Parent = workspace
	local function box(list, frame)
		local lo, hi = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
		for _, p in ipairs(list) do
			local h = p.Size / 2
			for _, sx in ipairs({ -1, 1 }) do for _, sy in ipairs({ -1, 1 }) do for _, sz in ipairs({ -1, 1 }) do
				local c = frame:PointToObjectSpace(p.CFrame:PointToWorldSpace(Vector3.new(sx * h.X, sy * h.Y, sz * h.Z)))
				lo = Vector3.new(math.min(lo.X, c.X), math.min(lo.Y, c.Y), math.min(lo.Z, c.Z))
				hi = Vector3.new(math.max(hi.X, c.X), math.max(hi.Y, c.Y), math.max(hi.Z, c.Z))
			end end end
		end
		return lo, hi
	end
	local function fmt(lo, hi)
		return string.format("x %6.1f..%6.1f  y %6.1f..%6.1f  z %6.1f..%6.1f", lo.X, hi.X, lo.Y, hi.Y, lo.Z, hi.Z)
	end
	local function partsIn(root, pred)
		local out = {}
		for _, d in ipairs(root and root:GetDescendants() or {}) do
			if d:IsA("BasePart") and (not pred or pred(d)) then table.insert(out, d) end
		end
		return out
	end
	local i = 0
	for _, race in ipairs({ "Kingdom", "Midnight", "Temple", "Pirates" }) do
		Visuals.sideRace = { race, race }
		for _, bt in ipairs({ "Barracks", "Citadel" }) do
			i += 1
			local b = Config.Buildings[bt]
			local e = { btype = bt, side = 1, x = i * 60, z = 0, size = b.size }
			local bm = select(2, Visuals.buildBuilding(e, folder))
			local frame = bm:GetAttribute("InteriorFrame")
			print("== " .. race .. " " .. bt .. " interior=" .. tostring(bm:GetAttribute("Interior")) .. " size=" .. tostring(bm:GetAttribute("InteriorSize")))
			if frame then
				local hd = bm:FindFirstChild("HD")
				print("   shell   " .. fmt(box(partsIn(hd), frame)))
				for _, p in ipairs(partsIn(hd)) do
					print(string.format("     %-14s %s", p.Name, fmt(box({ p }, frame))))
				end
				local room = bm:FindFirstChild("Interior")
				print("   walls   " .. fmt(box(partsIn(room, function(d) return d.Name == "Wall" end), frame)))
				local f = room and room:FindFirstChild("Furniture")
				print("   furnit  " .. fmt(box(partsIn(f), frame)))
				-- что из мебели выходит за внутреннюю грань стен (стены толщиной 0.5) или под пол
				local wlo, whi = box(partsIn(room, function(d) return d.Name == "Wall" end), frame)
				for _, p in ipairs(partsIn(f)) do
					local lo, hi = box({ p }, frame)
					if lo.X < wlo.X or hi.X > whi.X or lo.Z < wlo.Z or hi.Z > whi.Z or lo.Y < -0.3 then
						print(string.format("     снаружи: %-12s %s", p.Parent.Name .. "/" .. p.Name, fmt(lo, hi)))
					end
				end
				print("   door    " .. fmt(box(partsIn(bm:FindFirstChild("Door")), frame)))
			end
		end
	end
end
if SCENARIO == "table" then
	-- Стол с картой и фигурками: армия игрока на своей половине, прошлый ход врага на чужой
	Visuals.buildWorld({ nature = false })
	applyRace()
	buildMatch()
	local TableFigures = require("TableFigures")
	local draft = {
		{ class = "Spear", rank = 1, lane = 1 }, { class = "Spear", rank = 2, lane = 1 }, { class = "Archer", rank = 1, lane = 1 },
		{ class = "Cavalry", rank = 3, lane = 2 }, { class = "Siege", rank = 2, lane = 2 }, { class = "Archer", rank = 4, lane = 2 },
		{ class = "Cavalry", rank = 4, lane = 3 }, { class = "Siege", rank = 4, lane = 3 },
	}
	local enemy = { { class = "Spear", rank = 2, lane = 1 }, { class = "Cavalry", rank = 1, lane = 2 }, { class = "Archer", rank = 2, lane = 2 },
		{ class = "Siege", rank = 1, lane = 3 }, { class = "Spear", rank = 3, lane = 3 } }
	TableFigures.update(1, draft, enemy, Config.Map.LaneOffset, true)
	local figures = workspace:FindFirstChild("TableFigures")
	local count = figures and #figures:GetChildren() or 0
	print("-- стол: деталей фигурок " .. count)
	assert(count > 100, "фигурки не появились")
	TableFigures.update(1, {}, nil, Config.Map.LaneOffset, false)
	assert(#figures:GetChildren() == 0, "фигурки не убрались")
	TableFigures.update(1, draft, enemy, Config.Map.LaneOffset, true)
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
if SCENARIO == "cosmetics" then
	-- Награды между матчами в мире: знамёна четырёх рас и бойцы с парадным флажком (синие) и без (красные)
	local Cosmetics = require("Cosmetics")
	local folder = Instance.new("Folder")
	folder.Parent = workspace
	local ground = Instance.new("Part")
	ground.Size = Vector3.new(110, 1, 50)
	ground.CFrame = CFrame.new(0, -0.5, 0)
	ground.Color = Color3.fromRGB(96, 124, 62)
	ground.Parent = folder
	for i, race in ipairs({ "Kingdom", "Midnight", "Temple", "Pirates" }) do
		local at = Vector3.new(-30 + (i - 1) * 8, 0, -12)
		Cosmetics.buildBanner(folder, CFrame.lookAt(at, at + Vector3.new(0, 0, 1)), race, "Игрок")
	end
	-- табличка над героем: обычная рамка, нарисованная рамка из набора и то, что в бою свою нарисованную игрок не видит
	do
		local hero, character, head = Instance.new("Folder"), Instance.new("Model"), Instance.new("Part")
		head.Name, head.Parent = "Head", character
		hero.Character = character
		local function tag(badge, frame, side)
			hero:SetAttribute("CosBadge", badge)
			hero:SetAttribute("CosFrame", frame)
			hero:SetAttribute("MatchSide", side)
			Cosmetics.refreshTag(hero)
			return head:FindFirstChild("HeroTag")
		end
		assert(tag(nil, nil) == nil, "без облика таблички нет")
		local plain = tag("rookie", "guard", 1)
		assert(plain and not plain:FindFirstChild("Frame") and plain.PlayerToHideFrom == nil, "обычная рамка как была")
		local rich = tag(nil, "conqueror")
		assert(rich:FindFirstChild("Frame").Image ~= "" and rich:FindFirstChildOfClass("TextLabel").Text == "Покоритель" and rich.PlayerToHideFrom == nil, "рамка покорителя")
		assert(tag("rookie", "conqueror", 2).PlayerToHideFrom == hero, "в бою свою рамку игрок не видит")
		assert(#head:GetChildren() == 1, "табличка одна")
	end
	local x = -40
	for _, side in ipairs({ 1, 2 }) do
		Visuals.sideParade = { true, false }
		for _, class in ipairs(Config.ClassOrder) do
			local cls = Config.Classes[class]
			local s = 1 + Config.RankScale
			local e = { class = class, rank = 2, side = side, size = { cls.size[1] * s, cls.size[2] * s, cls.size[3] * s } }
			local cf = CFrame.lookAt(Vector3.new(x, e.size[2] / 2, 6), Vector3.new(x + 1, e.size[2] / 2, 6))
			Visuals.buildUnit(e, cf, folder)
			x += cls.size[3] + 4
		end
		x += 6
	end
	Visuals.sideParade = { false, false }
end
if SCENARIO == "battle" then
	-- Настоящий бой: сим играет 13 волн за обе стороны, на карте стоят юниты, руины и открытые ворота.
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
		require("GateLift").set(gates[side][lane].root.Parent, true)
		stats.gates += 1
	end
	Sim.buildBases(m)
	gates = Visuals.buildGates(folder)
	-- Бой волнами, как в «Главнокомандующем»: обе армии растут, на последней волне стоп-кадр
	m.buildingHpMult = Config.Army.buildingHpMult
	Sim.startWar(m)
	local ArmyM = require("Army").new(Config)
	local armies = { ArmyM.newState(), ArmyM.newState() }
	local WAVES, STOP_TIME = 13, 14
	for wave = 1, WAVES do
		for side = 1, 2 do
			local st = armies[side]
			ArmyM.deposit(st, 40, "bot")
			if ArmyM.tryOpenChoice(st, 0) then
				ArmyM.resolve(st, 1e9, {})
			end
			Sim.spawnWave(m, side, ArmyM.wave(st, wave), ArmyM.multiplier(st), Config.Army.maxAlivePerLane)
		end
		local t = 0
		local limit = (wave == WAVES) and STOP_TIME or Config.Army.waveEvery
		while t < limit and not m.winner do
			Sim.step(m, 0.1)
			t += 0.1
		end
		Sim.prune(m)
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
if SCENARIO == "matchintro" then
	-- Заставка матча целиком: серверная часть и настоящий клиентский скрипт вместе. Проигрывается от начала до
	-- конца с проверками; если задана секунда — останавливается на ней, и render.py рисует этот кадр.
	local r1, r2, kind, side, second = string.match(RACE or "", "^(%w+)%+(%w+):(%a+)(%d):?([%d%.]*)$")
	r1, r2, kind, side, second = r1 or "Kingdom", r2 or "Pirates", kind or "full", tonumber(side or 1), tonumber(second or "")
	-- Полная заставка идёт на своей карте (Королевство против Детей Полуночи), расы матча ей не важны.
	local Rules, IntroGeo, Bones = require("MatchIntroRules"), Visuals.Geo, require("IntroBones")
	-- волки и кабан: кости и размеры — из самой игры (BeastPose, CreepShapes)
	for _, name in ipairs({ "Creep_Wolf", "Creep_WolfLeader", "Creep_Boar" }) do
		local sh, sk = require("CreepShapes")[name], require("BeastPose").skeleton(name == "Creep_Boar")
		local h, c = sh.size[2], sh.center
		local bones = { { "Body", "", { 0, 0, 0 }, { -1, 0, 0, 0, 1, 0, 0, 0, -1 } } }
		for n, at in pairs(sk.at) do
			table.insert(bones, { n, sk.up[n] or "Body", { (at.X - c[1]) / h, (at.Y - c[2]) / h + 0.5, (at.Z - c[3]) / h }, { -1, 0, 0, 0, 1, 0, 0, 0, -1 } })
		end
		Bones[name] = { size = { sh.size[1] / h, 1, sh.size[3] / h }, bones = bones }
	end
	local full = kind == "full"
	if full then
		r1, r2 = Rules.STORY[1], Rules.STORY[2]
	end
	if second and not NO_WORLD then
		Visuals.buildWorld()
	end
	Visuals.setRaces(r1, r2)
	-- модели действующих лиц с их настоящими скелетами
	-- (папку уже мог создать buildWorld: вторую с тем же именем игра бы не увидела)
	local storage = game:GetService("ServerStorage")
	local store = storage:FindFirstChild("HDModels") or Instance.new("Folder")
	store.Name, store.Parent = "HDModels", storage
	for name, spec in pairs(full and Bones or {}) do
		local old = store:FindFirstChild(name)
		if old then
			old:Destroy()
		end
		local m = Instance.new("Model")
		m.Name = name
		local p = Instance.new("Part")
		p.Size = Vector3.new(spec.size[1], spec.size[2], spec.size[3])
		p.CFrame, p.Parent = CFrame.new(0, 0.5, 0), m
		local made = {}
		for _, b in ipairs(spec.bones) do
			made[b[1]] = Instance.new("Bone")
			made[b[1]].Name = b[1]
		end
		for _, b in ipairs(spec.bones) do
			made[b[1]].Parent = made[b[2]] or p
		end
		m.Parent = store
	end
	local clock = 1000
	os = setmetatable({ clock = function() return clock end }, { __index = os })
	task.delay = function() end
	local sleeping = {}
	task.wait = function(t)
		table.insert(sleeping, { co = coroutine.running(), at = clock + (t or 0.03) })
		return coroutine.yield()
	end
	task.spawn = function(f, ...)
		local ok, err = coroutine.resume(coroutine.create(f), ...)
		assert(ok, err)
	end
	local tick = game:GetService("RunService").RenderStepped
	getmetatable(workspace).BindToRenderStep = function(service, _, _, fn)
		service.RenderStepped:Connect(fn)
	end
	Enum.RenderPriority = { Camera = { Value = 200 }, First = { Value = 0 }, Last = { Value = 2000 } }
	local function frame(dt)
		clock += dt
		for i = #sleeping, 1, -1 do
			if sleeping[i].at <= clock then
				local s = table.remove(sleeping, i)
				local ok, err = coroutine.resume(s.co)
				assert(ok, err)
			end
		end
		tick:__fire(dt)
	end
	local arena = Instance.new("Folder")
	arena.Name, arena.Parent = "Arena", workspace
	if second and not NO_WORLD then
		local m = Sim.newMatch()
		m.onSpawn = function(e)
			if e.kind == "building" and not (full and e.btype == "Citadel") then
				Visuals.buildBuilding(e, arena)
			end
		end
		Sim.buildBases(m)
	end
	if second or full then
		Visuals.buildGates(arena)
	end

	-- игрок: герой у алтаря, два открытых окна и своё окно, которое игрок открыл сам
	local PlayersService = game:GetService("Players")
	local me = Instance.new("Player")
	me.Name, me.Parent = "Аня", PlayersService
	PlayersService.LocalPlayer = me
	local streamed = 0
	rawset(me, "RequestStreamAroundAsync", function() streamed += 1 end)
	local f = side == 2 and -1 or 1
	local body = Instance.new("Model")
	body.Name = "Аня"
	local function limb(name, size, dx, dy, color)
		local p = Instance.new("Part")
		p.Name, p.Size, p.Color = name, size, color
		p:SetAttribute("Off", Vector3.new(dx, dy, 0))
		p.Parent = body
		return p
	end
	local root = limb("HumanoidRootPart", Vector3.new(2, 2, 1), 0, 0, Color3.fromRGB(47, 95, 196))
	limb("Head", Vector3.new(1.2, 1.2, 1.2), 0, 1.6, Color3.fromRGB(242, 199, 154))
	limb("LeftLeg", Vector3.new(0.9, 2, 0.9), -0.5, -2, Color3.fromRGB(50, 56, 74))
	limb("RightLeg", Vector3.new(0.9, 2, 0.9), 0.5, -2, Color3.fromRGB(50, 56, 74))
	limb("Sword", Vector3.new(0.3, 0.4, 4), 1.4, 0, Color3.fromRGB(223, 232, 245)).Transparency = 0
	local hum = Instance.new("Humanoid")
	hum.HipHeight = 2
	hum.Parent = body
	body.PrimaryPart = root
	local hx, hz = -(Config.Map.CitadelX - Config.Hero.altarForward - 10) * f, -7 -- как altarSpawn в Heroes
	root.CFrame = CFrame.lookAt(Vector3.new(hx, IntroGeo.walkHeight(hx, hz) + 3, hz), Vector3.new(0, IntroGeo.walkHeight(hx, hz) + 3, hz))
	root.Anchored = false
	body.Parent = workspace
	me.Character = body
	local pg = Instance.new("PlayerGui")
	pg.Name, pg.Parent = "PlayerGui", me
	local windows = {}
	for _, name in ipairs({ "BattleUI", "SkillsUI", "BattleMap", "Collection" }) do
		local g = Instance.new("ScreenGui")
		g.Name, g.Enabled, g.Parent = name, true, pg
		windows[name] = g
	end
	local cam = Instance.new("Camera")
	cam.CameraType, cam.FieldOfView, cam.CFrame, cam.ViewportSize = Enum.CameraType.Custom, 70, CFrame.new(), Vector2.new(844, 390)
	workspace.CurrentCamera = cam
	local creeps = Instance.new("Folder")
	creeps.Name, creeps.Parent = "Creeps", workspace
	local wolf = Instance.new("Model")
	wolf:SetAttribute("Creep", true)
	local pelt = Instance.new("Part")
	pelt.Size, pelt.Color = Vector3.new(2, 2.4, 4.6), Color3.fromRGB(96, 98, 110)
	pelt.CFrame = CFrame.new(-150 * f, IntroGeo.heightAt(-150 * f, -65) + 1.4, -65)
	pelt.LocalTransparencyModifier, pelt.Parent = 0, wolf
	pelt.CastShadow = true
	wolf.PrimaryPart, wolf.Parent = pelt, creeps
	local sign, cleared = Instance.new("BillboardGui"), Instance.new("BillboardGui") -- надписи живого и зачищенного лагеря
	sign.Enabled, sign.Parent = true, pelt
	cleared.Enabled, cleared.Parent = false, pelt
	-- каменная рука лагеря голема в истории не видна, другие предметы лагерей на месте
	local decor = {}
	for _, name in ipairs({ "Camp_StoneHand", "Camp_Crystals" }) do
		local m, p = Instance.new("Model"), Instance.new("Part")
		m.Name, p.LocalTransparencyModifier, p.CastShadow = name, 0, true
		p.CFrame, p.Transparency = CFrame.new(0, -400, 0), 1
		p.Parent, m.Parent = m, workspace
		m:AddTag("ViewBlock")
		decor[name] = p
	end

	local failed = 0
	local function check(ok, text)
		if not ok then
			failed += 1
			print("-- НЕ ТАК: " .. text)
		end
	end
	local warned = {}
	warn = function(...)
		table.insert(warned, table.concat({ tostring((...)) }, " "))
	end
	local bank = require("SoundBank")
	local heard = {}
	bank.ui = function(name) heard[name] = true end
	__CACHE.LiteMode = { isOn = function() return false end, get = function() return 1 end, Changed = { Connect = function() end } }
	local touch = false
	__CACHE.UiFit = { compact = function() return touch end, isTouch = function() return touch end, onResize = function(_, fn) fn() end }
	local battle = Instance.new("Folder")
	battle.Name, battle.Parent = "BattleRemotes", game:GetService("ReplicatedStorage")
	local data = { introSeen = kind == "short" }
	local Profiles = require("Profiles")
	Profiles.get = function() return data end
	Profiles.update = function(_, fn) fn(data) end
	local Intro = require("MatchIntro")
	local remote = battle:FindFirstChild("Intro")
	local answers = 0
	rawset(remote, "FireServer", function()
		answers += 1
		remote.OnServerEvent:__fire(me)
	end)
	require("MatchIntroClient")
	local film, gui = pg:FindFirstChild("MatchIntroFilm"), pg:FindFirstChild("MatchIntro")
	check(film.Enabled == false and gui.Enabled == false, "до матча заставки нет")

	-- кости в превью не едут за моделью сами: ставим их в покой там, где сервер поставил модель
	local function restBones()
		for _, m in ipairs(full and workspace:FindFirstChild("MatchIntroCast"):GetChildren() or {}) do
			local role = Rules.role(m.Name)
			local spec = role and Bones[role.model]
			if spec and m:GetAttribute("Role") then
				local h = role.height or 0
				local foot = m:GetPivot() * CFrame.new(0, 0, (role.fwd or 0) * h)
				for _, b in ipairs(spec.bones) do
					local r = b[4]
					m:FindFirstChild(b[1], true).WorldCFrame = foot * CFrame.new(b[3][1] * h, b[3][2] * h, b[3][3] * h)
						* CFrame.new(0, 0, 0, r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9])
				end
			end
		end
	end
	local over = nil
	local aborted = false
	local function begin()
		over = false
		me:SetAttribute("MatchSide", side)
		task.spawn(function()
			if full then
				Intro.story({ me }, function(p) return p:GetAttribute("MatchSide") end, arena, function() return aborted end)
				over = true
				return
			end
			Intro.play({ me }, function(p) return p:GetAttribute("MatchSide") end, { r1, r2 }, function(e)
				local pos = Vector3.new(e.x, IntroGeo.walkHeight(e.x, e.z) + e.size[2] / 2, e.z)
				return Visuals.buildUnit(e, CFrame.lookAt(pos, pos + Vector3.new(e.fx, 0, 0)), arena)
			end, function() return aborted end)
			over = true
		end)
		restBones()
	end
	local function castLeft()
		local n = 0
		for _, m in ipairs(arena:GetChildren()) do
			n += m:GetAttribute("IntroCast") and 1 or 0
		end
		local roles = workspace:FindFirstChild("MatchIntroCast")
		return n + (roles and #roles:GetChildren() or 0)
	end
	-- герой и окна такие, как были до заставки
	local function restored(why)
		-- пока сервер ждёт остальных, герой стоит; кончилось ожидание — свободен
		local waits = workspace:GetAttribute("MatchIntro") ~= nil and me:GetAttribute("MatchSide") ~= nil
		check(root.Anchored == waits, why .. (waits and ": герой ждёт остальных" or ": герой свободен"))
		check(cam.CameraType == Enum.CameraType.Custom and cam.FieldOfView == 70, why .. ": камера обычная")
		check(game:GetService("ProximityPromptService").Enabled == true, why .. ": подсказки включены")
		check(film.Enabled == false, why .. ": полос нет")
		for _, p in ipairs(wolf:GetChildren()) do
			check(p.LocalTransparencyModifier == 0 and p.CastShadow == true, why .. ": волк снова виден")
		end
		check(decor.Camp_StoneHand.LocalTransparencyModifier == 0 and decor.Camp_StoneHand.CastShadow == true, why .. ": каменная рука снова видна")
		check(sign.Enabled == true and cleared.Enabled == false, why .. ": надписи лагерей как были")
		check((root.LocalTransparencyModifier or 0) == 0, why .. ": герой снова виден")
		check(#workspace:FindFirstChild("MatchIntroProps"):GetChildren() == 0, why .. ": предметы сцен убраны")
	end

	begin()
	check(castLeft() == (full and #Rules.StoryCast[1] + #Rules.StoryCast[2] + #Rules.Roles + 3 or 2 * #Rules.Cast), "актёры построены: " .. castLeft())
	check(not full or me.ReplicationFocus ~= nil, "карта подгружается вокруг камеры")
	check(streamed == #Rules.scenes(kind), "места сцен запрошены заранее")
	check(me:GetAttribute("MatchIntro") == kind, "вид заставки: " .. tostring(me:GetAttribute("MatchIntro")))
	local said, t = {}, 0
	local stopAt = second or 1e9
	while not over and t < stopAt - 1e-6 do
		local dt = math.min(1 / 30, stopAt - t)
		frame(dt)
		t += dt
		if film.Enabled then
			check(root.Anchored == true, "герой стоит")
			-- в истории на месте лагеря играют актёры: настоящих зверей не видно, в короткой они на месте
			for _, p in ipairs(wolf:GetChildren()) do
				check(p.LocalTransparencyModifier == (full and 1 or 0) and p.CastShadow == not full, "звери лагеря: " .. p.Name)
			end
			check(sign.Enabled == not full, "надпись лагеря")
			check(decor.Camp_StoneHand.LocalTransparencyModifier == (full and 1 or 0), "каменная рука")
			check(decor.Camp_Crystals.LocalTransparencyModifier == 0, "кристаллы лагеря на месте")
			if not second and t > 2 and not wolf:FindFirstChild("Late") then -- зверь подгрузился посреди показа
				local late = Instance.new("Part")
				late.Name, late.LocalTransparencyModifier, late.CastShadow = "Late", 0, true
				late.Parent = wolf
				creeps.DescendantAdded:__fire(late) -- превью само это событие не шлёт
			end
			for name, g in pairs(windows) do
				check(g.Enabled == false, "окно спрятано: " .. name)
			end
			local words = film:FindFirstChild("Words").Text
			if words ~= "" and said[#said] ~= words then
				table.insert(said, words)
				print(string.format("-- %5.1f с | %s | %s", t, film:FindFirstChild("Race").Text, (string.gsub(words, "\n", " / "))))
			end
			if math.abs(t - 1) < 0.01 then
				windows.BattleUI.Enabled = true -- окно боя включило себя само
			end
		end
		assert(t < 90, "заставка не кончается")
	end
	for _, w in ipairs(warned) do
		print("-- НЕ ТАК: " .. w)
		failed += 1
	end
	if second and full then
		-- кадр полной: где стоит каждый и как повёрнуты его кости (детали и камеру печатает общая часть ниже)
		local function put(cf)
			local v = { cf:GetComponents() }
			for i, x in ipairs(v) do
				v[i] = string.format("%.4f", x)
			end
			return table.concat(v, ",")
		end
		for name, a in pairs(require("MatchIntroStory").actors) do
			if a.feet.Position.Y > -100 then
				local out = {}
				local shape = a.model:FindFirstChildWhichIsA("BasePart", true)
				local O = require("OgrePose")
				for _, name in ipairs(a.ogre and O.NAMES or {}) do -- место и поворот каждой кости огра в мире
					local at = O.place(a.ogre.pose, name)
					table.insert(out, name .. "=" .. put(a.model:GetPivot() * a.ogre.middle * CFrame.new(at.Position * a.ogre.scale) * at.Rotation
						* a.rig.bones[name].rest))
				end
				for _, b in ipairs(a.rig and not a.beast and not a.ogre and a.rig.order or {}) do
					table.insert(out, b.name .. "=" .. put(a.feet * CFrame.new(b.at) * b.turn * b.rest))
				end
				print("-- role|" .. Rules.role(name).model .. "|" .. put(a.model:GetPivot()) .. "|" .. table.concat(out, ";")
					.. "|" .. put(shape.CFrame) .. "|" .. shape.Size.X .. "," .. shape.Size.Y .. "," .. shape.Size.Z)
				local model = Rules.role(name).model
				if a.beast then -- подробная модель для render.py: движение каждой кости от покоя
					local h, c = Rules.role(name).height, require("CreepShapes")[model].center
					local s = h / require("CreepShapes")[model].size[2]
					local base, up, at, list = a.model:GetPivot() * a.beast.middle, require("BeastPose").skeleton(a.beast.boar).up, {}, {}
					local function whole(n)
						if n == nil or n == "Body" then
							return base
						end
						if not at[n] then
							local b, pivot = a.rig.bones[n], CFrame.new(require("BeastPose").skeleton(a.beast.boar).at[n] * s)
							at[n] = whole(up[n]) * pivot * b.rest * (b.bone.Transform or CFrame.identity) * b.inv * pivot:Inverse()
						end
						return at[n]
					end
					for _, n in ipairs({ "Body", table.unpack(a.rig.order) }) do
						n = type(n) == "table" and n.name or n
						local cf = whole(n)
						local v = { cf:GetComponents() }
						for i, x in ipairs(v) do
							v[i] = string.format("%.5f", x)
						end
						table.insert(list, n .. " " .. table.concat(v, " "))
					end
					print(string.format("-- creep|%s|%.4f|%s", model, s, table.concat(list, ";")))
				end
			end
		end
		for _, m in ipairs(arena:GetChildren()) do
			if m:GetAttribute("IntroCast") and m.PrimaryPart.Position.Y > -100 then
				print("-- unit|" .. m:GetAttribute("Kind") .. "|" .. put(m.PrimaryPart.CFrame) .. "|" .. m.PrimaryPart.Size.Y)
				m:Destroy()
			end
		end
		for _, d in ipairs(workspace.MatchIntroProps:GetDescendants()) do
			if d:IsA("ParticleEmitter") and d.Enabled and d.Rate > 0 then
				print(string.format("-- smoke|%s|%s", put(d.Parent.CFrame), d.Name))
			end
		end
		for _, m in ipairs(workspace:FindFirstChild("MatchIntroCast"):GetChildren()) do
			if m:GetAttribute("Role") then
				m:Destroy()
			end
		end
	elseif second then
		-- кадр: сварки в превью нет, поэтому детали ставим к корню сами
		for _, m in ipairs({ body, workspace.MatchIntroProps:FindFirstChild("IntroHero") }) do
			for _, p in ipairs(m:GetChildren()) do
				if p:GetAttribute("Off") then
					p.CFrame = m:FindFirstChild("HumanoidRootPart").CFrame * CFrame.new(p:GetAttribute("Off"))
				end
			end
		end
		for _, m in ipairs(arena:GetChildren()) do
			if m:GetAttribute("IntroCast") and m.PrimaryPart.Position.Y > -100 then
				local side_, i = m:GetAttribute("Side"), m:GetAttribute("IntroCast")
				local size = Config.Classes[Rules.Cast[i]].size
				local e = { class = Rules.Cast[i], rank = 1, side = side_, lane = 2, size = size }
				Visuals.buildUnit(e, m.PrimaryPart.CFrame, arena)
			end
		end
		for _, m in ipairs(arena:GetChildren()) do
			if m:GetAttribute("IntroCast") then
				m:Destroy()
			end
		end
		for _, p in ipairs(body:GetChildren()) do
			p.Transparency = p.LocalTransparencyModifier == 1 and 1 or p.Transparency
		end
		for _, p in ipairs(wolf:GetChildren()) do
			p.Transparency = p.LocalTransparencyModifier
		end
	end
	if second then
		local e, a = cam.CFrame.Position, cam.CFrame.Position + cam.CFrame.LookVector * 20
		print(string.format("-- spawn|%.2f,%.2f,%.2f|%.2f,%.2f,%.2f", e.X, e.Y, e.Z, a.X, a.Y, a.Z))
		print("-- fov|" .. cam.FieldOfView)
		print("-- up|" .. tostring(cam.CFrame.UpVector.X) .. "," .. tostring(cam.CFrame.UpVector.Y) .. "," .. tostring(cam.CFrame.UpVector.Z))
	else
		local scenes = Rules.scenes(kind)
		local speaking = 0
		for _, scene in ipairs(scenes) do
			speaking += scene.text and 1 or 0
		end
		check(#said == speaking, "сказаны слова всех сцен: " .. #said)
		check(math.abs(t - Rules.length(kind)) < 0.5, "длится сколько задумано: " .. t)
		check(over and castLeft() == 0 and workspace:GetAttribute("MatchIntro") == nil and me:GetAttribute("MatchIntro") == nil, "сервер всё убрал")
		check(data.introSeen == true and answers == 1, "метка в профиле, один ответ серверу")
		restored("конец")
		check(windows.BattleUI.Enabled and windows.SkillsUI.Enabled and windows.BattleMap.Enabled, "окна боя вернулись")
		check(not windows.Collection.Enabled, "окно, открытое в лобби, осталось закрытым")
		check(heard.Horn == true, "рог слышен")

		-- «Пропустить» в каждой сцене: всё возвращается сразу, матч не ждёт
		local from = 0.7
		for _, scene in ipairs(scenes) do
			data.introSeen = kind == "short"
			answers = 0
			begin()
			t = 0
			while t < from do
				frame(1 / 30)
				t += 1 / 30
			end
			gui:FindFirstChild("Skip").Activated:__fire()
			restored("пропуск в сцене " .. scene.id)
			gui:FindFirstChild("Skip").Activated:__fire()
			check(answers == 1, "второе нажатие ничего не шлёт")
			frame(0.2)
			check(over == true and castLeft() == 0, "после пропуска матч идёт: " .. scene.id)
			from += scene.time
		end

		-- вышел из матча посреди заставки: карта боя обратно не включается
		begin()
		frame(0.5)
		windows.BattleMap.Enabled = true
		frame(0.5)
		me:SetAttribute("MatchSide", nil)
		restored("выход из матча")
		check(windows.BattleMap.Enabled == false and windows.BattleUI.Enabled == true, "после выхода карты боя нет, остальное на месте")
		frame(0.2)
		check(over == true and me:GetAttribute("MatchIntro") == nil, "вышедшего никто не ждёт")

		-- герой погиб и появился заново: новый тоже стоит, потом свободен
		begin()
		frame(0.5)
		local again = body:Clone()
		again.Parent = workspace
		me.Character = again
		frame(0.1)
		check(again:FindFirstChild("HumanoidRootPart").Anchored == true, "новый герой стоит")
		gui:FindFirstChild("Skip").Activated:__fire()
		frame(0.2)
		check(again:FindFirstChild("HumanoidRootPart").Anchored == false, "новый герой свободен")
		me.Character = body
		root.Anchored = false

		-- возродился и пропустил в одном кадре: новый герой всё равно ждёт остальных
		begin()
		frame(0.5)
		local quick = body:Clone()
		quick.Parent = workspace
		quick:FindFirstChild("HumanoidRootPart").Anchored = false
		me.Character = quick
		gui:FindFirstChild("Skip").Activated:__fire()
		check(quick:FindFirstChild("HumanoidRootPart").Anchored == true, "возродился и сразу пропустил: герой стоит")
		frame(0.2)
		check(quick:FindFirstChild("HumanoidRootPart").Anchored == false, "возродился и сразу пропустил: потом свободен")
		me.Character = body
		quick:Destroy()
		root.Anchored = false

		-- свою уже пропустил, а соперник ещё смотрит: видна плашка
		workspace:SetAttribute("MatchIntro", "Kingdom|Pirates")
		check(gui.Enabled and gui:FindFirstChild("Waiting").Visible, "плашка ожидания")
		local fresh = body:Clone() -- сбросил персонажа, пока ждёт
		fresh.Parent = workspace
		fresh:FindFirstChild("HumanoidRootPart").Anchored = false
		me.Character = fresh
		me.CharacterAdded:__fire(fresh)
		check(fresh:FindFirstChild("HumanoidRootPart").Anchored == true, "сброшенный герой стоит, пока ждёт")
		workspace:SetAttribute("MatchIntro", nil)
		check(not gui.Enabled and not gui:FindFirstChild("Waiting").Visible, "плашка ушла")
		check(fresh:FindFirstChild("HumanoidRootPart").Anchored == false, "дождался: сброшенный герой свободен")
		me.Character = body
		fresh:Destroy()

		-- матч упал: меток не осталось
		begin()
		frame(0.5)
		Intro.clear()
		restored("матч упал")
		check(workspace:GetAttribute("MatchIntro") == nil, "метки сняты")
		frame(0.2)

		-- король доехал поздно: показ начался без него и берёт его, как только он появится
		if full then
			begin()
			local king = workspace:FindFirstChild("MatchIntroCast"):FindFirstChild("King")
			local cast = king.Parent
			king.Parent = nil
			for _ = 1, 40 do
				frame(0.1)
			end
			check(film.Enabled and require("MatchIntroStory").actors.King == nil, "показ идёт без короля")
			king.Parent = cast
			for _ = 1, 7 do
				frame(0.1)
			end
			check(require("MatchIntroStory").actors.King ~= nil, "опоздавший король в показе")
			gui:FindFirstChild("Skip").Activated:__fire()
			check(next(require("MatchIntroStory").actors) == nil, "после показа ссылок на модели нет")
			frame(0.2)
		end

		-- клиент молчит: сервер ждёт не дольше срока
		rawset(remote, "FireServer", function() end)
		data.introSeen = kind == "short"
		begin()
		t = 0
		while not over do
			frame(0.1)
			t += 0.1
		end
		check(t <= Rules.deadline(kind) + 0.3 and t > Rules.length(kind), "молчащего ждём до срока: " .. t)
		print(string.format("-- заставка %s, сторона %d: ошибок %d", kind, side, failed))
	end
	assert(failed == 0, "заставка матча: ошибок " .. failed)
end

if SCENARIO == "anim" then
	-- Позы анимации: по строке на класс, слева направо покой, два кадра шага, замах, удар, попадание, гибель.
	-- В рендере сварка не двигает детали, поэтому позу применяем сами: тем же расчётом, что и клиент в игре.
	local Animator = require("UnitAnimator")
	local folder = Instance.new("Folder")
	folder.Parent = workspace
	local ground = Instance.new("Part")
	ground.Size = Vector3.new(110, 1, 150)
	ground.CFrame = CFrame.new(0, -0.5, 0)
	ground.Color = Color3.fromRGB(96, 124, 62)
	ground.Parent = folder
	if RACE then
		Visuals.sideRace = { RACE1, RACE2 }
	end
	local function applyPose(model, pose)
		local joints, welded = {}, {}
		for _, d in ipairs(model:GetDescendants()) do
			if d.ClassName == "Weld" then
				joints[d.Part0] = joints[d.Part0] or {}
				table.insert(joints[d.Part0], d)
			elseif d.ClassName == "WeldConstraint" then
				welded[d.Part0] = welded[d.Part0] or {}
				table.insert(welded[d.Part0], d.Part1)
			end
		end
		local moved = 0
		local function place(part0, newCF, oldCF)
			local delta = newCF * oldCF:Inverse()
			for _, p in ipairs(welded[part0] or {}) do
				p.CFrame = delta * p.CFrame
			end
			for _, w in ipairs(joints[part0] or {}) do
				local pivot = w.Part1
				local old = pivot.CFrame
				local off = pose[string.sub(w.Name, 3)]
				if off then
					moved += 1
				end
				local new = newCF * w.C0 * (off or CFrame.new())
				place(pivot, new, old)
				pivot.CFrame = new
			end
		end
		local root = model.PrimaryPart
		place(root, root.CFrame, root.CFrame)
		return moved
	end
	local T = Animator.AttackTime
	local total = 0
	for row, class in ipairs(Config.ClassOrder) do
		local cls = Config.Classes[class]
		local frames = {
			{ move = 0 },
			{ move = 1, phase = math.pi / 2 },
			{ move = 1, phase = math.pi * 1.5 },
			{ move = 0, atk = T[class] * (class == "Siege" and 0.04 or 0.2) },
			{ move = 0, atk = T[class] * (class == "Siege" and 0.15 or 0.4) },
			{ move = 0, hit = Animator.HitTime / 2 },
			{ move = 0, die = Animator.DeathTime },
		}
		for col, f in ipairs(frames) do
			local rank = 2
			local e = { class = class, rank = rank, side = (row % 2 == 0) and 2 or 1, size = { cls.size[1] * 1.1, cls.size[2] * 1.1, cls.size[3] * 1.1 } }
			local pos = Vector3.new(-36 + (col - 1) * 12, e.size[2] / 2, -45 + (row - 1) * 30)
			local _, model = Visuals.buildUnit(e, CFrame.lookAt(pos, pos + Vector3.new(1, 0, 0.35)), folder)
			f.cls, f.now, f.seed = class, 0, 0
			total += applyPose(model, Animator.pose(f))
		end
	end
	print("-- анимация: суставов сдвинуто " .. total)
end
if SCENARIO == "hd" then
	-- HD-модели: вместо настоящих мешей из генератора — грубые заготовки из деталей с теми же именами частей.
	-- Заготовки нарочно в 3 раза крупнее, сдвинуты и с атрибутом Yaw: код должен сам вписать и поставить их.
	-- Слева направо: старый копейщик, HD синий и красный (ранги 1 и 4), затем HD-поза шага, удара и гибели;
	-- справа старая казарма и HD-казарма.
	local Animator = require("UnitAnimator")
	local store = Instance.new("Folder")
	store.Name = "HDModels"
	store.Parent = game:GetService("ServerStorage")
	local function piece(m, name, size, pos, color, shape)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = CFrame.new(Vector3.new(100, 50, 100) + pos)
		p.Color = color
		if shape then p.Shape = shape end
		p.Parent = m
		return p
	end
	local steel, cloth, wood = Color3.fromRGB(170, 176, 186), Color3.fromRGB(200, 200, 196), Color3.fromRGB(124, 88, 54)
	local spear = Instance.new("Model")
	spear.Name = "Kingdom_Spear"
	piece(spear, "body", Vector3.new(4.6, 4.8, 2.6), Vector3.new(0, 9.6, 0), cloth)
	piece(spear, "body", Vector3.new(2.9, 2.9, 2.9), Vector3.new(0, 13.5, 0), steel, Enum.PartType.Ball)
	piece(spear, "left leg", Vector3.new(1.7, 7.2, 1.8), Vector3.new(-1.2, 3.6, 0), wood)
	piece(spear, "right leg", Vector3.new(1.7, 7.2, 1.8), Vector3.new(1.2, 3.6, 0), wood)
	piece(spear, "left arm with shield", Vector3.new(1.3, 4.2, 1.4), Vector3.new(-3.0, 9.6, 0), cloth)
	piece(spear, "left arm with shield", Vector3.new(0.5, 4.6, 4.6), Vector3.new(-3.8, 9.0, -0.6), steel)
	piece(spear, "right arm with spear", Vector3.new(1.3, 4.2, 1.4), Vector3.new(3.0, 9.6, 0), cloth)
	piece(spear, "right arm with spear", Vector3.new(0.5, 16, 0.5), Vector3.new(3.4, 10, -1), wood)
	spear.Parent = store
	local giant = spear:Clone() -- облик поздних волн: выше, с крупным флагом и искрами
	giant.Name = "Kingdom_Spear_3"
	giant:SetAttribute("Height", 11)
	giant.Parent = store
	local barr = Instance.new("Model")
	barr.Name = "Kingdom_Barracks"
	barr:SetAttribute("Yaw", 90)
	barr:SetAttribute("RoomRect", "0.1,0.8,0.15,0.85")
	barr:SetAttribute("DoorArch", "-3,3,9,1.5")
	piece(barr, "walls", Vector3.new(26, 10, 34), Vector3.new(0, 5, 0), Color3.fromRGB(150, 146, 136))
	piece(barr, "walls", Vector3.new(24, 9, 32), Vector3.new(0, 14.5, 0), Color3.fromRGB(230, 224, 210))
	piece(barr, "roof", Vector3.new(28, 6, 36), Vector3.new(0, 22, 0), Color3.fromRGB(120, 62, 44))
	piece(barr, "door", Vector3.new(1, 7, 5), Vector3.new(13.2, 3.5, 0), Color3.fromRGB(84, 58, 36)) -- дверь на +X: Yaw 90 разворачивает её вперёд
	piece(barr, "windows", Vector3.new(1, 1, 1), Vector3.new(0, 1, 17.2), Color3.fromRGB(160, 200, 230)) -- мелочь, не окно
	
	barr.Parent = store
	-- мебель казармы: две койки, стол и стойка с копьями; опора — центр пола
	local inter = Instance.new("Model")
	inter.Name = "Kingdom_Barracks_Interior"
	local function prop(name, size, pos, color)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = CFrame.new(Vector3.new(0, 0, 0) + pos)
		p.Color = color
		p.Parent = inter
	end
	prop("bunk", Vector3.new(2.4, 1.2, 5), Vector3.new(-4, 0.9, 2), wood)
	prop("bunk", Vector3.new(2.4, 1.2, 5), Vector3.new(4, 0.9, 2), wood)
	prop("table", Vector3.new(3, 1.6, 2), Vector3.new(0, 1.1, 3.5), Color3.fromRGB(150, 100, 60))
	prop("rack", Vector3.new(3, 4, 0.6), Vector3.new(-3.6, 2, -4.6), steel)
	inter.WorldPivot = CFrame.new()
	inter.Parent = store

	local folder = Instance.new("Folder")
	folder.Parent = workspace
	local ground = Instance.new("Part")
	ground.Size = Vector3.new(120, 1, 50)
	ground.CFrame = CFrame.new(0, -0.5, 0)
	ground.Color = Color3.fromRGB(96, 124, 62)
	ground.Parent = folder
	local function applyPose(model, pose)
		local joints, welded = {}, {}
		for _, d in ipairs(model:GetDescendants()) do
			if d.ClassName == "Weld" then
				joints[d.Part0] = joints[d.Part0] or {}
				table.insert(joints[d.Part0], d)
			elseif d.ClassName == "WeldConstraint" then
				welded[d.Part0] = welded[d.Part0] or {}
				table.insert(welded[d.Part0], d.Part1)
			end
		end
		local function place(part0, newCF, oldCF)
			local delta = newCF * oldCF:Inverse()
			for _, p in ipairs(welded[part0] or {}) do
				p.CFrame = delta * p.CFrame
			end
			for _, w in ipairs(joints[part0] or {}) do
				local pivot = w.Part1
				local old = pivot.CFrame
				local new = newCF * w.C0 * (pose[string.sub(w.Name, 3)] or CFrame.new())
				place(pivot, new, old)
				pivot.CFrame = new
			end
		end
		place(model.PrimaryPart, model.PrimaryPart.CFrame, model.PrimaryPart.CFrame)
	end
	local cls = Config.Classes.Spear
	local x = -40
	local function unit(rank, side, pose, hd, look)
		local s = 1 + Config.RankScale * (rank - 1)
		local e = { class = "Spear", rank = rank, side = side, look = look, size = { cls.size[1] * s, cls.size[2] * s, cls.size[3] * s } }
		Config.Graphics.HDModels = hd
		local cf = CFrame.lookAt(Vector3.new(x, e.size[2] / 2, 0), Vector3.new(x + 0.5, e.size[2] / 2, 1))
		local _, model = Visuals.buildUnit(e, cf, folder)
		Config.Graphics.HDModels = true
		if pose then
			pose.cls, pose.now, pose.seed = "Spear", 0, 0
			applyPose(model, Animator.pose(pose))
		end
		x += 6
		return model
	end
	unit(1, 1, nil, false)
	local m = unit(1, 1, nil, true)
	local top, bottom, joints, hdParts = -math.huge, math.huge, {}, 0
	for _, d in ipairs(m:GetDescendants()) do
		if d.ClassName == "Weld" then
			table.insert(joints, string.sub(d.Name, 3))
		elseif d:IsA("BasePart") and d.Name ~= "Root" and d.Name ~= "Joint" then
			top = math.max(top, d.CFrame.Y + d.Size.Y / 2)
			bottom = math.min(bottom, d.CFrame.Y - d.Size.Y / 2)
			hdParts += 1
		end
	end
	table.sort(joints)
	print(string.format("-- hd юнит: деталей %d, низ %.2f, верх %.2f, суставы %s", hdParts, bottom, top, table.concat(joints, ",")))
	unit(4, 2, nil, true)
	x -= 34
	m = unit(2, 1, nil, true, 3)
	print(string.format("-- hd гигант: облик %s, верх %.1f, искры %s", tostring(m:GetAttribute("Look")), m:GetAttribute("Top"), tostring(m:FindFirstChild("Embers") ~= nil)))
	x += 28
	local T = Animator.AttackTime.Spear
	unit(2, 1, { move = 1, phase = math.pi / 2 }, true)
	unit(2, 1, { move = 0, atk = T * 0.4 }, true)
	unit(2, 2, { move = 0, die = Animator.DeathTime }, true)
	for i, hd in ipairs({ false, true }) do
		local b = Config.Buildings.Barracks
		local e = { btype = "Barracks", side = 1, x = 14 + (i - 1) * 22, z = 0, size = b.size }
		Config.Graphics.HDModels = hd
		local bm = select(2, Visuals.buildBuilding(e, folder))
		Config.Graphics.HDModels = true
		local h = bm:FindFirstChild("HD")
		if h then
			local lo, hi = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
			for _, p in ipairs(h:GetDescendants()) do
				if p:IsA("BasePart") then
					local c, sz = p.CFrame.Position, p.Size / 2
					lo = Vector3.new(math.min(lo.X, c.X - sz.X), math.min(lo.Y, c.Y - sz.Y), math.min(lo.Z, c.Z - sz.Z))
					hi = Vector3.new(math.max(hi.X, c.X + sz.X), math.max(hi.Y, c.Y + sz.Y), math.max(hi.Z, c.Z + sz.Z))
				end
			end
			print(string.format("-- hd казарма: x %.1f..%.1f, y %.1f..%.1f, z %.1f..%.1f", lo.X, hi.X, lo.Y, hi.Y, lo.Z, hi.Z))
		end
	end
	-- Цитадель: HD-корпус должен встать ровно под общую крышу-штаб (верх корпуса на RoofY - 2), крыша остаётся
	do
		local cit = Instance.new("Model")
		cit.Name = "Kingdom_Citadel"
		piece(cit, "walls", Vector3.new(60, 90, 60), Vector3.new(0, 45, 0), Color3.fromRGB(150, 150, 150))
		cit.Parent = store
		local c = Config.Buildings.Citadel
		local cm = select(2, Visuals.buildBuilding({ btype = "Citadel", side = 1, x = 80, z = 0, size = c.size }, folder))
		local h = cm:FindFirstChild("HD")
		local top, n = -math.huge, 0
		for _, p in ipairs(h and h:GetDescendants() or {}) do
			if p:IsA("BasePart") then top = math.max(top, p.CFrame.Position.Y + p.Size.Y / 2) end
		end
		for _, p in ipairs(cm:GetDescendants()) do
			if p:IsA("BasePart") and not (h and p:IsDescendantOf(h)) then n += 1 end
		end
		print(string.format("-- hd цитадель: корпус %s, верх корпуса над основанием %.2f, деталей крыши %d",
			tostring(h ~= nil), top - Config.Map.BaseHeight, n))
		cit:Destroy()
	end
	-- казарма с интерьером «глазами игрока внутри»: внешняя модель и потолок спрятаны, как это делает клиент
	local b = Config.Buildings.Barracks
	local bm = select(2, Visuals.buildBuilding({ btype = "Barracks", side = 2, x = 14, z = 30, size = b.size }, folder))
	local room = bm:FindFirstChild("Interior")
	local walls, furniture = 0, 0
	for _, d in ipairs(room and room:GetDescendants() or {}) do
		if d.Name == "Wall" then walls += 1 end
	end
	local f = room and room:FindFirstChild("Furniture")
	furniture = f and #f:GetChildren() or 0
	print(string.format("-- hd интерьер: атрибут %s, стен %d, мебели %d, размер %s", tostring(bm:GetAttribute("Interior")),
		walls, furniture, tostring(bm:GetAttribute("InteriorSize") and bm:GetAttribute("InteriorSize").X)))
	local door = bm:FindFirstChild("Door")
	local leaves, hinged = door and door:GetChildren() or {}, 0
	for _, leaf in ipairs(leaves) do
		if leaf:GetAttribute("Hinge") and #leaf:GetChildren() > 0 then hinged += 1 end
	end
	print(string.format("-- hd дверь: створок %d, с петлями %d", #leaves, hinged))
	bm:FindFirstChild("HD"):Destroy()
	for _, d in ipairs(room:GetChildren()) do
		if d.Name == "Ceiling" then d:Destroy() end
	end
end
if SCENARIO == "fx" then
	-- Прогон клиентского скрипта эффектов без Studio: настоящие модели юнитов, все виды событий с сервера
	-- и две секунды кадров. Проверяет, что скрипт не падает, суставы двигаются, а эффекты появляются и исчезают.
	local realTypeof = typeof
	typeof = function(v)
		if isV(v) then return "Vector3" end
		if isC(v) then return "CFrame" end
		return realTypeof(v)
	end
	local clock = 100
	os = setmetatable({ clock = function() return clock end }, { __index = os })
	task.wait = function(t)
		clock += (t or 0.03) -- иначе ожидание загрузки звуков никогда не кончится
	end
	local delayed = {}
	task.delay = function(t, f, ...)
		table.insert(delayed, { at = clock + t, f = f, args = { ... } })
	end

	local arena = Instance.new("Folder")
	arena.Name = "Arena"
	arena.Parent = workspace
	local ground = Instance.new("Part")
	ground.Size = Vector3.new(120, 1, 80)
	ground.CFrame = CFrame.new(0, -0.5, 0)
	ground.Color = Color3.fromRGB(96, 124, 62)
	ground.Parent = workspace
	if RACE then
		Visuals.sideRace = { RACE1, RACE2 }
	end
	local models = {}
	for i, class in ipairs(Config.ClassOrder) do
		for side = 1, 2 do
			local cls = Config.Classes[class]
			local e = { class = class, rank = 3, side = side, size = { cls.size[1] * 1.2, cls.size[2] * 1.2, cls.size[3] * 1.2 } }
			local f = (side == 1) and 1 or -1
			local pos = Vector3.new(-f * 9, e.size[2] / 2, -24 + i * 12)
			local root, model = Visuals.buildUnit(e, CFrame.lookAt(pos, pos + Vector3.new(f, 0, 0)), arena)
			model:SetAttribute("UnitId", #models + 1)
			table.insert(models, { root = root, model = model, class = class, f = f })
		end
	end

	local RS = game:GetService("ReplicatedStorage")
	local sharedFolder = Instance.new("Folder")
	sharedFolder.Name = "Shared"
	sharedFolder.Parent = RS
	local remotes = Instance.new("Folder")
	remotes.Name = "BattleRemotes"
	remotes.Parent = RS
	for _, n in ipairs({ "Fx", "State", "Move" }) do
		local r = Instance.new("RemoteEvent")
		r.Name = n
		r.Parent = remotes
	end
	local hum = Instance.new("Humanoid")
	local character = Instance.new("Model")
	hum.Parent = character
	local localPlayer = Instance.new("Player")
	localPlayer.Character = character
	Instance.new("PlayerGui").Parent = localPlayer
	localPlayer.PlayerGui.Name = "PlayerGui"
	game:GetService("Players").LocalPlayer = localPlayer
	workspace.CurrentCamera = { CFrame = CFrame.new(0, 20, 40) }

	getmetatable(workspace).Emit = function() end -- частиц заглушка не рисует
	require("BattleFX")
	-- заодно прогоняем скрипт окружения: мельничное колесо, птицы, листья
	local world = Instance.new("Folder")
	world.Name = "World"
	world.Parent = workspace
	local spin = Instance.new("Model")
	spin.Name = "Spinner"
	spin:SetAttribute("SpinSpeed", 1)
	local hub = Instance.new("Part")
	hub.Name = "Hub"
	hub.Parent = spin
	local blade = Instance.new("Part")
	blade.Name = "Blade"
	blade.CFrame = CFrame.new(0, 5, 0)
	blade.Parent = spin
	local blade2 = Instance.new("Part")
	blade2.Name = "Blade"
	blade2.CFrame = CFrame.new(0, -5, 0)
	blade2.Parent = spin
	spin.Parent = world
	local bladeStart = blade.CFrame
	require("Ambience")

	local function welds()
		local sum, n = 0, 0
		for _, u in ipairs(models) do
			for _, d in ipairs(u.model:GetDescendants()) do
				if d.ClassName == "Weld" then
					n += 1
					sum += d.C0.Position.X + d.C0.Position.Y * 3 + d.C0.Position.Z * 7 + d.C0.LookVector.Y * 11
				end
			end
		end
		return sum, n
	end
	local before, jointCount = welds()
	local Fx = remotes.Fx.OnClientEvent
	local events = {}
	for _, u in ipairs(models) do
		local p = u.root.Position
		table.insert(events, { k = "hit", unit = u.model, target = models[1].model, pos = p + Vector3.new(u.f * 4, 0, 0), cls = u.class })
		table.insert(events, { k = "shot", from = p, to = p + Vector3.new(u.f * 30, 0, 6), heavy = u.class == "Siege", unit = u.model, target = models[2].model })
	end
	table.insert(events, { k = "shot", from = Vector3.new(-40, 20, 0), to = Vector3.new(0, 3, 0), heavy = true }) -- башня: без моделей
	table.insert(events, { k = "boom", pos = Vector3.new(30, 0, -10), size = Vector3.new(10, 26, 10), big = false })
	table.insert(events, { k = "gate", pos = Vector3.new(-40, 8, 10), time = 3.5 })
	table.insert(events, { k = "crumble", pos = Vector3.new(-30, 13, -20), size = Vector3.new(10, 26, 10) })
	table.insert(events, { k = "stand", pos = Vector3.new(0, 0, 20), radius = 20 })
	table.insert(events, { k = "нет такого" })
	table.insert(events, { k = "shot", from = "мусор" })
	Fx:__fire(events)

	local frame = game:GetService("RunService").RenderStepped
	local fxFolder = workspace:FindFirstChild("BattleFX")
	local peak, moved = 0, false
	local tick = 0
	local function step(n)
		for _ = 1, n do
			clock += 1 / 30
			for i = #delayed, 1, -1 do
				if delayed[i].at <= clock then
					local d = table.remove(delayed, i)
					d.f(table.unpack(d.args))
				end
			end
			-- идут навстречу друг другу: как на сервере, 10 раз в секунду пачка «номер, x, y, z, поворот»
			tick += 1
			if tick % 3 == 0 then
				local b = buffer.create(#models * 10)
				for i, u in ipairs(models) do
					u.x = (u.x or u.root.Position.X) + u.f * 0.6
					local o = (i - 1) * 10
					buffer.writeu16(b, o, i)
					buffer.writei16(b, o + 2, math.floor(u.x * 16 + 0.5))
					buffer.writei16(b, o + 4, math.floor(u.root.Position.Y * 16 + 0.5))
					buffer.writei16(b, o + 6, math.floor(u.root.Position.Z * 16 + 0.5))
					buffer.writei16(b, o + 8, math.floor(math.atan2(-u.f, 0) / math.pi * 32767 + 0.5))
				end
				remotes.Move.OnClientEvent:__fire(b)
			end
			frame:__fire(1 / 30)
			peak = math.max(peak, #fxFolder:GetChildren())
			local nowSum = welds()
			if math.abs(nowSum - before) > 0.01 then
				moved = true
			end
		end
	end
	step(12)
	Fx:__fire({ { k = "die", unit = models[3].model, cls = models[3].class }, { k = "die", unit = models[8].model, cls = "Siege" } })
	step(10)
	local midCount = #fxFolder:GetChildren()
	-- кадр для рендера снимаем здесь, в разгар эффектов
	local snapshot = {}
	for _, p in ipairs(fxFolder:GetChildren()) do
		local c = Instance.new("Part")
		c.Size, c.CFrame, c.Color, c.Shape = p.Size, p.CFrame, p.Color, p.Shape
		c.Transparency = (p.Transparency > 0.85) and 1 or 0
		table.insert(snapshot, c)
	end
	models[3].model:Destroy()
	arena.ChildRemoved:__fire(models[3].model)
	-- модели едут по пачкам сервера
	assert(math.abs(models[1].root.Position.X - models[1].x) < 0.7, "боец не доехал до места из пачки: "
		.. models[1].root.Position.X .. " / " .. models[1].x)
	-- дальние бойцы: камера далеко, полных моделей не больше лимита, остальные — фигурки
	local lod = workspace:FindFirstChild("UnitLod")
	local function hiddenCount()
		local n = 0
		for _, u in ipairs(models) do
			local any = nil
			for _, d in ipairs(u.model:GetDescendants()) do
				if d:IsA("BasePart") and d ~= u.root then
					any = d
					break
				end
			end
			if u.model.Parent and any and any.LocalTransparencyModifier == 1 then
				n += 1
			end
		end
		return n
	end
	workspace.CurrentCamera = { CFrame = CFrame.new(0, 20, 1000) }
	step(10)
	local farProxies, farHidden = #lod:GetChildren(), hiddenCount()
	-- полосы здоровья (как вешает сервер: BillboardGui → подложка → заливка): все раненые, кроме каждого третьего
	local barOf = {}
	for i, u in ipairs(models) do
		if u.model.Parent then
			local bb = Instance.new("BillboardGui")
			bb.Enabled = true
			local back = Instance.new("Frame")
			back.Parent = bb
			local fill = Instance.new("Frame")
			fill.Size = UDim2.fromScale(i % 3 == 0 and 1 or 0.5, 1)
			fill.Parent = back
			bb.Parent = u.root
			barOf[u] = { bb = bb, wounded = i % 3 ~= 0 }
		end
	end
	workspace.CurrentCamera = { CFrame = CFrame.new(0, 20, 40) }
	step(10)
	local nearProxies, nearHidden = #lod:GetChildren(), hiddenCount()
	local barsShown, woundedNear = 0, 0
	for u, b in pairs(barOf) do
		if b.bb.Enabled then
			barsShown += 1
			assert(b.wounded, "полоса здоровья видна у целого бойца")
		end
		if b.wounded and u ~= models[8] and (u.root.Position - Vector3.new(0, 20, 40)).Magnitude < Config.Graphics.HealthBarDistance * 0.85 then
			woundedNear += 1
		end
	end
	assert(not (barOf[models[8]] and barOf[models[8]].bb.Enabled), "полоса здоровья у падающего бойца")
	assert(barsShown <= Config.Graphics.HealthBars, "полос здоровья больше лимита: " .. barsShown)
	assert(barsShown == math.min(woundedNear, Config.Graphics.HealthBars), "полосы не у всех ближайших раненых: " .. barsShown .. " из " .. woundedNear)
	print(string.format("-- полосы здоровья: видно %d (раненых рядом %d, лимит %d)", barsShown, woundedNear, Config.Graphics.HealthBars))
	-- лёгкий режим: полной моделью только DetailUnits ближайших
	local LiteMode = require("LiteMode")
	local liteLimit = Config.Graphics.Lite.DetailUnits
	Config.Graphics.Lite.DetailUnits = 3
	-- факел в мире гаснет в лёгком режиме и загорается обратно
	local torchPart = Instance.new("Part")
	torchPart.Parent = workspace
	local torch = Instance.new("PointLight")
	torch.Enabled = true
	torch.Parent = torchPart
	-- камень площади в лёгком режиме остаётся с картинкой (просьба ilias); при LobbyMaterials = false становится гладким, неон остаётся
	assert(Config.Graphics.Lite.LobbyMaterials ~= false, "в лёгкой графике площадь снова гладкая")
	local plaza = Instance.new("Folder")
	plaza.Name = "LobbyCastle"
	local stone, lamp = Instance.new("Part"), Instance.new("Part")
	stone.Material, stone.MaterialVariant, lamp.Material = Enum.Material.Limestone, "LobbyAshlar", Enum.Material.Neon
	stone.Parent, lamp.Parent = plaza, plaza
	plaza.Parent = workspace
	local Lighting = game:GetService("Lighting")
	Lighting.GlobalShadows = true -- сервер включил тени уже после входа игрока
	LiteMode.set(true)
	assert(stone.Material == Enum.Material.Limestone and stone.MaterialVariant == "LobbyAshlar", "лёгкая графика сняла картинку с камня площади")
	LiteMode.set(false)
	Config.Graphics.Lite.LobbyMaterials = false
	LiteMode.set(true)
	step(10)
	assert(Lighting.GlobalShadows == false, "тени не погасли в лёгком режиме")
	assert(torch.Enabled == false, "свет в мире не погас в лёгком режиме")
	local liteHidden = hiddenCount()
	assert(stone.Material == Enum.Material.SmoothPlastic and stone.MaterialVariant == "", "камень площади не стал гладким")
	assert(lamp.Material == Enum.Material.Neon, "неон площади погас в лёгком режиме")
	LiteMode.set(false)
	assert(stone.Material == Enum.Material.Limestone and stone.MaterialVariant == "LobbyAshlar", "камень площади не вернулся")
	Config.Graphics.Lite.LobbyMaterials = true
	plaza:Destroy()
	assert(torch.Enabled == true, "свет в мире не вернулся после лёгкого режима")
	assert(Lighting.GlobalShadows == true, "тени не вернулись после лёгкого режима")
	torchPart:Destroy()
	Config.Graphics.Lite.DetailUnits = liteLimit
	-- клавиша L переключает режим туда и обратно
	local uis = game:GetService("UserInputService")
	local function pressL()
		uis.InputBegan:__fire({ KeyCode = Enum.KeyCode.L }, false)
		return LiteMode.choice()
	end
	assert(pressL() == "auto" and not LiteMode.isOn(), "после «Полной» клавиша L не дала «Авто»")
	assert(pressL() == "light" and LiteMode.isOn(), "клавиша L не включила лёгкий режим")
	assert(pressL() == "full" and not LiteMode.isOn(), "клавиша L не выключила лёгкий режим")
	-- «Авто» на компьютере: короткий провал кадров не в счёт, долгий включает лёгкую; выбор «Полная» не трогается
	do
		local hb = game:GetService("RunService").Heartbeat
		local function run(seconds, dt)
			for _ = 1, math.ceil(seconds / dt) do
				hb:__fire(dt)
			end
		end
		run(Config.Graphics.Lite.AutoWait, 0.5)
		pressL()
		run(12, 0.1)
		run(6, 1 / 60)
		run(12, 0.1)
		assert(LiteMode.choice() == "auto" and not LiteMode.isOn(), "«Авто»: короткий провал кадров включил лёгкую")
		uis.WindowFocusReleased:__fire()
		run(40, 0.1)
		uis.WindowFocused:__fire()
		assert(not LiteMode.isOn(), "«Авто»: свёрнутое окно приняли за слабый компьютер")
		run(Config.Graphics.Lite.AutoSeconds + 6, 0.1)
		assert(LiteMode.choice() == "auto" and LiteMode.isOn(), "«Авто»: при 10 кадрах в секунду лёгкая не включилась")
		LiteMode.set(false)
		run(30, 0.1)
		assert(not LiteMode.isOn(), "«Полная» сама сменилась на лёгкую")
	end
	step(10)
	print(string.format("-- дальние бойцы: камера далеко — фигурок %d, спрятано моделей %d; рядом — фигурок %d, спрятано %d; лёгкий режим (3 полных) — спрятано %d",
		farProxies, farHidden, nearProxies, nearHidden, liteHidden))
	local alive = 0
	for _, u in ipairs(models) do
		if u.model.Parent then
			alive += 1
		end
	end
	assert(farHidden >= alive - 1 and farProxies >= (alive - 1) * 2, "вдали бойцы не стали фигурками")
	assert(nearHidden == 0 and nearProxies == 0, "вблизи остались фигурки")
	assert(liteHidden >= alive - 3 - 1, "лёгкий режим не ограничил полные модели")
	assert(hiddenCount() == 0, "после выхода из лёгкого режима модели не вернулись")
	step(200)
	local left = #fxFolder:GetChildren()
	print(string.format("-- эффекты: суставов %d, двигались %s, деталей эффектов на пике %d, в середине %d, осталось %d",
		jointCount, tostring(moved), peak, midCount, left))
	local ambience = workspace:FindFirstChild("Ambience")
	assert(ambience and #ambience:GetChildren() >= 15, "птицы не появились")
	assert((blade.CFrame.Position - bladeStart.Position).Magnitude > 0.5, "мельница не крутится")
	assert(math.abs(blade.CFrame.Position.Magnitude - 5) < 0.01, "лопасть ушла с окружности")
	-- Roblox выгружает деталь или всю мельницу и возвращает ту же самую, уже повёрнутую
	do
		local frame = game:GetService("RunService").RenderStepped
		local function whole(when)
			assert((blade.CFrame.Position + blade2.CFrame.Position).Magnitude < 0.01, "крылья разъехались " .. when)
		end
		whole("до выгрузки")
		blade.Parent = nil
		spin.DescendantRemoving:__fire(blade)
		local parked = blade.CFrame.Position
		for _ = 1, 20 do
			frame:__fire(0.05)
		end
		assert((blade.CFrame.Position - parked).Magnitude < 1e-6, "выгруженная деталь осталась в списке вращения")
		blade.Parent = spin
		spin.DescendantAdded:__fire(blade)
		frame:__fire(0.05)
		whole("после возврата детали")
		-- новая деталь вместо выгруженной
		spin.DescendantRemoving:__fire(blade)
		blade:Destroy()
		blade = Instance.new("Part")
		blade.Name, blade.CFrame, blade.Parent = "Blade", bladeStart, spin
		spin.DescendantAdded:__fire(blade)
		frame:__fire(0.05)
		whole("после замены детали")
		for _ = 1, 3 do
			spin.Parent = nil
			world.DescendantRemoving:__fire(spin)
			assert(#spin.DescendantAdded.handlers == 0 and #spin.DescendantRemoving.handlers == 0, "подписки выгруженной мельницы остались")
			spin.Parent = world
			world.DescendantAdded:__fire(spin)
			frame:__fire(0.3)
			whole("после возврата мельницы")
		end
		assert(#spin.DescendantAdded.handlers == 1, "мельница отслеживается не один раз")
	end
	assert(moved, "суставы не двигались")
	assert(peak > 20, "эффекты не появились")
	assert(peak <= (Config.Graphics.MaxFxParts or 180) + 30, "эффектов больше лимита")
	assert(left == 0, "эффекты не убрались: " .. left)
	for _, c in ipairs(snapshot) do
		c.Parent = workspace
	end
	world:Destroy()
	ambience:Destroy()
end
-- Свет: сервер ставит закат, базы рас и лёгкая графика меняют его у игрока, без картинок неба работает замена
if SCENARIO == "light" then
	local hero, gui = Instance.new("Player"), Instance.new("Folder")
	gui.Name, gui.Parent = "PlayerGui", hero
	rawset(game:GetService("Players"), "LocalPlayer", hero)
	__CACHE.UiFit = { compact = function() return false end, onResize = function(_, f) f() end }
	local Lighting = game:GetService("Lighting")
	local Profiles = require("LightProfiles")
	local Lite = require("LiteMode")
	Lite.set(false)
	require("TerrainGen").applyLighting()
	local lobby = Profiles.get("Lobby")
	assert(Lighting.ClockTime == 16.8, "время суток")
	for name, class in pairs(Profiles.CLASSES) do
		local o = Profiles.object(name)
		assert(o and o.ClassName == class, "нет " .. name)
	end
	local LIMIT = { AtmosphereDensity = 1, AtmosphereOffset = 1, AtmosphereHaze = 10, AtmosphereGlare = 10, SkyLight = 1,
		SkyReflect = 1, ShadowSoftness = 1, Contrast = 1, Saturation = 1, Bloom = 1, BloomSize = 56, SunRays = 1, SunSize = 60, MoonSize = 60,
		Clouds = 1, CloudsDensity = 1, ClockTime = 24, BloomThreshold = 4, Brightness = 10, Stars = 5000, Exposure = 3, Latitude = 90 }
	local LOW = { Latitude = -90 } -- у остальных полей нижняя граница 0
	for _, name in ipairs({ "Lobby", "Kingdom", "Midnight", "Temple", "Pirates" }) do
		for _, opts in ipairs({ {}, { lite = true }, { noSky = true }, { lite = true, noSky = true } }) do
			local p = Profiles.get(name, opts)
			assert(Profiles.SKIES[p.Sky], name .. ": нет такого неба")
			for field, where in pairs(Profiles.FIELDS) do
				assert(p[field] ~= nil, name .. ": нет поля " .. field)
				if where[3] then
					assert(#p[field] == 3, name .. ": " .. field .. " не цвет")
				else
					assert(p[field] >= (LOW[field] or 0) and p[field] <= LIMIT[field], name .. ": " .. field .. " за границами Roblox")
				end
			end
			for field in pairs(p) do
				assert(field == "Sky" or Profiles.FIELDS[field], name .. ": лишнее поле " .. field)
			end
		end
	end
	for _, name in ipairs({ "Midnight", "Temple" }) do
		assert(Profiles.get(name, { lite = true }).OutdoorAmbient[1] > Profiles.get(name).OutdoorAmbient[1], name .. ": на телефоне темно")
	end

	-- картинки неба не загружаются, потом загрузились
	local RS = game:GetService("RunService")
	RS.Heartbeat = { Wait = function() end }
	local CP, loads = game:GetService("ContentProvider"), false
	CP.PreloadAsync = function(_, list, cb)
		for _, image in ipairs(list) do
			-- движок может вернуть адрес в другом виде: сверка идёт по номеру
			cb("https://assetdelivery.roblox.com/v1/asset?id=" .. string.match(image.Image, "%d+"), loads and Enum.AssetFetchStatus.Success or Enum.AssetFetchStatus.Failure)
		end
	end
	local air = Profiles.object("BaseWarsAtmosphere")
	local Director = require("LightDirector")
	CP.GetAssetFetchStatus = function()
		return loads and Enum.AssetFetchStatus.Success or Enum.AssetFetchStatus.Failure
	end
	local wait, seen, tries = task.wait, false, 0
	task.wait = function(t) -- пауза перед новой попыткой: после второй неудачи замена уже стоит
		if (t or 0) < 1 then
			return
		end
		tries += 1
		if tries == 1 then
			assert(Lighting.EnvironmentDiffuseScale == 1, "замена неба после первой же неудачи")
			return
		end
		seen = seen or Lighting.EnvironmentDiffuseScale == 0 and air.Haze > 3
		loads = true
	end
	Director.start()
	task.wait = wait
	assert(seen, "без картинок неба нет замены")
	assert(Lighting.EnvironmentDiffuseScale == 1 and air.Haze == lobby.AtmosphereHaze, "закат не вернулся, когда небо загрузилось")

	-- свет встаёт сразу, без плавного перехода: на слабом устройстве он тянулся бы секундами
	game:GetService("TweenService").Create = function()
		error("свет базы не должен меняться плавно")
	end
	-- первые кадры дымку заменяет туман: настоящая ещё окрашена прежним небом
	local veil = 0
	RS.Heartbeat = { Wait = function()
		veil += 1
		if veil == 2 then
			assert(air.Parent == nil and Lighting.FogEnd < 2000 and Lighting.EnvironmentDiffuseScale == 0, "дымка прежнего неба не закрыта")
			Lite.set(true)
			assert(air.Parent == nil and Lighting.FogEnd < 2000, "туман сбился при смене графики")
			Lite.set(false)
		end
	end }
	local beat, last, jump = RS.Heartbeat.Wait, nil, 0
	RS.Heartbeat = { Wait = function()
		beat()
		local c = air.Parent and air.Color or Lighting.FogColor
		jump = last and math.max(jump, math.abs(c.R - last.R), math.abs(c.G - last.G), math.abs(c.B - last.B)) or 0
		last = c
	end }
	Director.use("Temple")
	assert(jump < 0.02, "цвет дымки меняется скачком: " .. jump)
	assert(veil > 60 and veil < 300, "туман стоит кадров: " .. veil)
	assert(air.Parent == Lighting and Lighting.FogEnd == 100000, "дымка базы не вернулась")
	assert(Lighting.EnvironmentDiffuseScale == Profiles.get("Temple").SkyLight, "свет от неба не вернулся")
	-- ушли раньше, чем туман снялся
	local quick = false
	RS.Heartbeat = { Wait = function()
		if not quick then
			quick = true
			Director.use(nil)
			assert(air.Parent == Lighting and Lighting.FogEnd == 100000 and air.Haze == lobby.AtmosphereHaze, "туман остался в лобби")
		end
	end }
	Director.use("Midnight")
	assert(quick and Director.current() == "Lobby" and air.Parent == Lighting, "туман базы вернулся после выхода")
	RS.Heartbeat = { Wait = function() end }
	Director.use("Temple")
	assert(air.Haze == Profiles.get("Temple").AtmosphereHaze, "свет базы не включился")
	assert(Profiles.object("BaseWarsSky").SkyboxUp == "rbxassetid://" .. Profiles.SKIES[Profiles.get("Temple").Sky].up, "небо базы не включилось")
	local clouds, bloom = Profiles.object("BaseWarsClouds"), Profiles.object("BaseWarsBloom")
	clouds.Enabled, bloom.Enabled = true, true
	Lite.set(true)
	assert(Lighting.Brightness == Profiles.get("Temple", { lite = true }).Brightness, "нет версии для телефона")
	assert(clouds.Enabled == false and bloom.Enabled == true, "в лёгкой графике гаснут облака, свечение остаётся")
	Lite.set(false)
	assert(clouds.Enabled == true, "облака не вернулись")
	Director.use("Pirates")
	assert(Lighting.GeographicLatitude == Profiles.get("Pirates").Latitude, "солнце базы не на своём месте")
	Director.use(nil)
	assert(air.Haze == lobby.AtmosphereHaze and Lighting.ClockTime == 16.8 and Lighting.GeographicLatitude == lobby.Latitude, "свет лобби не вернулся")

	-- вход на базу и возвращение по кадрам: свет меняется в том же кадре, что и место героя, и раньше живности
	local life = {}
	local function living(race)
		return function()
			assert(Director.current() == race, "живность базы раньше света")
			life[race] = true
			return function()
				life[race] = nil
			end
		end
	end
	__CACHE.HomeLife = { Temple = living("Temple"), Pirates = living("Pirates") }
	local folder, char, root = Instance.new("Folder"), Instance.new("Model"), Instance.new("Part")
	folder.Name, folder.Parent = "HomeBases", workspace
	root.Parent, char.PrimaryPart, hero.Character = char, root, char
	local plaza, a, b = CFrame.new(1500, 60, 0), CFrame.new(0, 0, 9000), CFrame.new(5000, 0, 9000)
	local function goto(cf)
		root.CFrame = cf
	end
	local function mark(race, origin)
		hero:SetAttribute("HomeRace", race)
		hero:SetAttribute("HomeOrigin", origin)
	end
	local far, early = Instance.new("Folder"), Instance.new("Part") -- деталь пришла раньше скрипта, графика уже лёгкая
	far.Name, far.Parent, early.Parent = "FarDetail", folder, far
	Lite.set(true)
	local frames = {
		{ "до переноса на базу", function()
			assert(early.LocalTransparencyModifier == 1, "мелочь вдали, пришедшая раньше скрипта, видна в лёгкой графике")
			Lite.set(false)
			assert(early.LocalTransparencyModifier == 0, "мелочь вдали не вернулась в обычной графике")
			mark("Temple", a)
		end, "Lobby" },
		{ "прибытие", function() goto(a) end, "Temple" },
		{ "выход: герой ещё на базе", function() mark(nil, nil) end, "Temple" },
		{ "герой в лобби", function() goto(plaza) end, "Lobby" },
		{ "снова на базе", function() mark("Temple", a) goto(a) end, "Temple" },
		{ "перенос на другую базу", function() mark("Pirates", b) end, "Temple" },
		{ "прибытие на другую базу", function() goto(b) end, "Pirates" },
		{ "без тела", function() mark(nil, nil) hero.Character = nil end, "Pirates" },
		{ "возродился в лобби", function() goto(plaza) hero.Character = char end, "Lobby" },
		{ "на базе перед Ареной", function() mark("Temple", a) goto(a) end, "Temple" },
		{ "с базы сразу в подземелье: его свет не сброшен", function() mark(nil, nil) goto(plaza) Director.use("Hypogeum") end, "Hypogeum" },
	}
	goto(plaza)
	local n = 0
	RS.PreRender = { Wait = function()
		local was = frames[n]
		if was then
			assert(Director.current() == was[3], was[1] .. ": свет " .. Director.current())
			local want = Profiles.get(was[3])
			assert(air.Haze == want.AtmosphereHaze and Lighting.ClockTime == want.ClockTime, was[1] .. ": профиль встал не целиком")
		end
		n += 1
		if not frames[n] then
			error("кадры кончились", 0)
		end
		frames[n][2]()
	end }
	local _, stopped = pcall(function()
		require("HomeWorld")
	end)
	assert(stopped == "кадры кончились", tostring(stopped))
	assert(next(life) == nil, "живность базы осталась в лобби")
	print("-- свет баз: 11 кадров входа, выхода и перехода в порядке")
	print("-- свет: 5 профилей, лёгкая графика, замена неба и возврат в порядке")
	return
end

if SCENARIO == "lobby" then
	-- Прогон серверного скрипта без Studio: очередь, бой двух игроков, выход из матча, выход из игры, следующий матч.
	-- Время поддельное: task.wait двигает часы и выполняет действия «игроков», назначенные на этот момент.
	local clock = 1000
	os = setmetatable({ clock = function() return clock end }, { __index = os })
	local actions = {}
	local function at(delay, f)
		table.insert(actions, { t = clock + delay, f = f })
	end
	local function runDue()
		local again = true
		while again do
			again = false
			for i, a in ipairs(actions) do
				if a.t <= clock then
					table.remove(actions, i)
					a.f()
					again = true
					break
				end
			end
		end
	end
	task.wait = function(t)
		clock += (t or 0.03)
		runDue()
	end
	task.spawn = function(f, ...)
		return f(...)
	end

	local PlayersService = game:GetService("Players")
	local list = {}
	rawset(PlayersService, "__players", list)
	local function newPlayer(name)
		local p = Instance.new("Player")
		p.Name = name
		p.DisplayName = name
		p.UserId = 9000 + #list -- сервер ведёт статистику матча по UserId
		p.Parent = PlayersService
		table.insert(list, p)
		return p
	end
	-- Заставку матча здесь никто не смотрит (клиента нет), а время проверок отсчитано от начала боя: сервер ставит
	-- её и сразу убирает. Сами сцены и ожидание проверяют matchintro и roomflow.
	require("MatchIntroRules").deadline = function()
		return 0
	end
	local A, B, C = newPlayer("Аня"), newPlayer("Боря"), newPlayer("Вика")
	-- облики из коллекции (их ставит CosmeticsServer по профилю): знамя и парадный облик у Ани
	A:SetAttribute("CosBanner", "Midnight")
	A:SetAttribute("CosParade", true)

	-- вход в игру: точка появления в лобби есть раньше, чем начали грузиться модели и мир; а кто успел
	-- появиться на поле боя, того сервер возвращает во двор замка
	local HD = require("HDModels")
	local loadAssets, spawnFirst = HD.loadAssets, false
	HD.loadAssets = function(...)
		spawnFirst = workspace:FindFirstChild("LobbySpawn") ~= nil and workspace:FindFirstChild("LobbyCastle") ~= nil
		return loadAssets(...)
	end
	local early = Instance.new("Model")
	local earlyRoot = Instance.new("Part")
	earlyRoot.Name = "HumanoidRootPart"
	earlyRoot.CFrame = CFrame.new(0, 100, 0)
	earlyRoot.Parent = early
	early.PrimaryPart = earlyRoot
	early.Parent = workspace
	C.Character = early

	local BattleSim = require("BattleSim") -- бой сервера: проверке Рога нужно открыть его без сноса башен
	local newSim, SERVER_SIM = BattleSim.new, nil
	BattleSim.new = function(...)
		SERVER_SIM = newSim(...)
		return SERVER_SIM
	end
	require("BattleServer")
	BattleSim.new = newSim
	local lastMatch -- матч сервера: проверке сообщений о башнях
	local newMatch = SERVER_SIM.newMatch
	SERVER_SIM.newMatch = function(...)
		lastMatch = newMatch(...)
		return lastMatch
	end
	HD.loadAssets = loadAssets
	assert(spawnFirst, "лобби: точки появления нет до загрузки мира — игрок встанет на поле боя")
	assert(Visuals.inLobby(earlyRoot.Position), "лобби: появившийся на поле боя не возвращён в замок-лобби")
	C.Character = nil
	early:Destroy()
	local remotes = game:GetService("ReplicatedStorage"):FindFirstChild("BattleRemotes")
	local botStart, botArmyAt70 = nil, nil -- герой бота, вставший за Борю
	local botFar = 0 -- дальше всего от места, где встал: бот бегает в лес и обратно к казне, смотрим по нескольким моментам
	local function sampleBot()
		local brain = require("BotHero").brain(2)
		if brain and botStart then
			botFar = math.max(botFar, (Vector3.new(brain.pos.x, 0, brain.pos.z) - botStart).Magnitude)
		end
	end
	for _, t in ipairs({ 120, 140, 180, 200, 220, 240 }) do
		at(t, sampleBot)
	end
	local Lobby, ArmyChoice = remotes.Lobby.OnServerEvent, remotes.ArmyChoice.OnServerEvent

	-- последнее сообщение игроку по событию remote, подходящее под условие
	local function last(remote, player, pred)
		for i = #__FIRED, 1, -1 do
			local f = __FIRED[i]
			if f.remote == remote and f.player == player and (not pred or pred(f.data)) then
				return f.data
			end
		end
		return nil
	end
	local function count(remote, player, pred)
		local n = 0
		for _, f in ipairs(__FIRED) do
			if f.remote == remote and f.player == player and (not pred or pred(f.data)) then
				n += 1
			end
		end
		return n
	end
	local checks = {}
	local function check(name, ok)
		table.insert(checks, (ok and "да " or "НЕТ ") .. name)
		assert(ok, "лобби: " .. name)
	end

	clock += 1
	Lobby:__fire(A, "pvp")
	check("Аня одна в очереди на бой с игроком", last("Lobby", A).status == "queued" and last("Lobby", A).mode == "duel")
	check("матч без второго игрока не начался", last("State", A) == nil)
	clock += 1
	Lobby:__fire(A, "cancel")
	check("отмена поиска возвращает в лобби", last("Lobby", A).status == "idle")
	clock += 1
	Lobby:__fire(A, "pvp")

	-- дальше всё происходит внутри матча, который запустит нажатие Бори
	at(20, function()
		check("Аня и Боря в одном матче", last("Lobby", A).status == "playing" and last("Lobby", B).status == "playing")
		check("Аня играет не с ботом", last("State", A).vsBot == false)
		Lobby:__fire(C, "bot")
		local c = last("Lobby", C)
		check("обычной заявке место на учебную арену не пишем", c.lessonPlace == nil)
		check("Вика в очереди, арена занята", c.status == "queued" and c.position == 1 and c.arena ~= nil)
		clock += 1
		Lobby:__fire(C, "cancel")
		clock += 1
		Lobby:__fire(C, "bot", "tutorial")
		check("в очереди на учебный бой видно место", last("Lobby", C).mode == "tutorial" and last("Lobby", C).lessonPlace == 1)
		clock += 1
		Lobby:__fire(C, "cancel")
		clock += 1
		Lobby:__fire(C, "bot")
		check("Вике матч не начали", last("State", C) == nil)
		local id = last("State", A).matchId
		check("в состоянии есть номер матча", type(id) == "number")
		do -- награды в мире: знамя Ани у её алтаря, флажки на спинах её бойцов, у Бори их нет
			local banners = workspace:FindFirstChild("MatchBanners")
			local banner = banners and banners:FindFirstChild("PersonalBanner")
			check("знамя Ани стоит у алтаря", banner ~= nil and banner:GetAttribute("Race") == "Midnight"
				and #banners:GetChildren() == 1)
			local flags = { 0, 0 }
			for _, d in ipairs(workspace:GetDescendants()) do
				if d.Name == "ParadeFlag" then
					local model = d.Parent
					local side = model and model:GetAttribute("Side")
					if side then
						flags[side] += 1
					end
				end
			end
			check(("флажки парада только у бойцов Ани (%d у Ани, %d у Бори)"):format(flags[1], flags[2]), flags[1] > 0 and flags[2] == 0)
		end
		local creepFolder = workspace:FindFirstChild("Creeps")
		local markers, mobs = 0, 0
		for _, ch in ipairs(creepFolder and creepFolder:GetChildren() or {}) do
			if ch.Name == "CampMarker" then
				markers += 1
			elseif ch:GetAttribute("Creep") then
				mobs += 1
			end
		end
		local nCamps = 2 * #require("Config").Creeps.camps
		check("на карте " .. nCamps .. " кэмпов с метками (" .. markers .. ") и существа в них (" .. mobs .. ")", markers == nCamps and mobs >= nCamps)
		local altars = workspace:FindFirstChild("HeroAltars")
		check("у алтарей стоят казна и гоблин", altars ~= nil and altars:FindFirstChild("Treasury1") ~= nil and altars:FindFirstChild("Goblin2") ~= nil)
		do -- прилавок навеса ниже, чем у лавки из деталей: на нём склянки, а не висящие кубы (Studio, 552366b)
			local storage = game:GetService("ServerStorage")
			local had = storage:FindFirstChild("HDModels")
			local store = had or Instance.new("Folder")
			store.Name, store.Parent = "HDModels", storage
			local mine = {}
			for name, size in pairs({ Shop_Goblin_Empty = Vector3.new(7.7, 7, 5), Reward_Elixir = Vector3.new(2.4, 3.16, 2.5) }) do
				if not store:FindFirstChild(name) then
					local m, p = Instance.new("Model"), Instance.new("Part")
					m.Name, p.Size, p.Parent, m.Parent = name, size, m, store
					table.insert(mine, m)
				end
			end
			local shop = require("Heroes").buildGoblin(2)
			local flasks, foot = 0, shop:FindFirstChild("Counter").Position.Y - 1.3
			for _, m in ipairs(shop:GetChildren()) do
				local p = m.Name == "Flask" and m:FindFirstChildWhichIsA("BasePart", true)
				if p and math.abs(p.Position.Y - p.Size.Y / 2 - foot - 2.02) < 0.05 then
					flasks += 1
				end
			end
			check("на прилавке гоблина две склянки и нет кубов", flasks == 2 and not shop:FindFirstChild("Relic") and not shop:FindFirstChild("Potion"))
			for _, m in ipairs(mine) do
				m:Destroy()
			end
			if not had then
				store:Destroy()
			end
		end
		check("у гоблина есть лавка", game:GetService("ReplicatedStorage"):FindFirstChild("HeroRemotes"):FindFirstChild("Shop") ~= nil)
		local a = last("State", A).army
		check("армия Ани на 1 уровне, волна идёт сама", a ~= nil and a.level == 1 and last("State", A).wave == 1)
	end)
	at(30, function()
		-- Умения классов: герой Ани с телом стоит у кэмпа, все умения A и B каждого класса применяются по мобам
		local Heroes, Creeps, Skills = require("Heroes"), require("Creeps"), require("Skills")
		local SkillEvent = game:GetService("ReplicatedStorage"):FindFirstChild("HeroRemotes").Skill.OnServerEvent
		local HC = require("Config").HeroClasses
		local target
		for _, ch in ipairs(workspace:FindFirstChild("Creeps"):GetChildren()) do
			if ch:GetAttribute("Creep") and Creeps.get(ch) then
				target = ch
				break
			end
		end
		local body = Instance.new("Model")
		body.Name = A.Name
		local hum = Instance.new("Humanoid")
		hum.MaxHealth, hum.Health, hum.WalkSpeed = 100, 100, 16
		hum.Parent = body
		local root = Instance.new("Part")
		root.Name = "HumanoidRootPart"
		root.CFrame = CFrame.new(Creeps.get(target).root.Position + Vector3.new(5, 0, 0))
		root.Parent = body
		body.PrimaryPart = root -- как у настоящего персонажа: PivotTo переносит по корню
		body.Parent = workspace
		A.Character = body
		local function campHp() -- здоровье всех живых мобов на карте
			local sum = 0
			for _, ch in ipairs(workspace:FindFirstChild("Creeps"):GetChildren()) do
				local c = Creeps.get(ch)
				sum += c and c.hum.Health or 0
			end
			return sum
		end
		Heroes.addXp(A, 5000)
		check("опыт поднял героя до 10 уровня", A:GetAttribute("HeroLevel") == 10)
		local hpBefore = campHp()
		-- лучей в превью нет, а рывок и скачок без пола под точкой не срабатывают: здесь пол прямо под ногами
		local Sight = require("Sight")
		local floorY = Sight.floorY
		Sight.floorY = function(pos)
			return pos.Y - 3
		end
		local cast, total = 0, 0
		for _, id in ipairs(HC.order) do
			for _, v in ipairs({ "A", "B", "C" }) do
				A:SetAttribute("HeroClass", id)
				Skills.reset(A)
				-- встать у самого крепкого живого моба: прежние могли уже погибнуть
				local bestHp = 0
				for _, ch in ipairs(workspace:FindFirstChild("Creeps"):GetChildren()) do
					local c = Creeps.get(ch)
					if c and c.hum.Health > bestHp then
						target, bestHp = ch, c.hum.Health
					end
				end
				root.CFrame = CFrame.new(Creeps.get(target) and Creeps.get(target).root.Position + Vector3.new(5, 0, 0) or root.Position)
				for _, slot in ipairs({ "Q", "W", "E" }) do
					Skills.pick(A, slot, HC[id][slot][v] and v or "A")
				end
				for _, slot in ipairs({ "Q", "W" }) do
					if HC[id][slot][v] then
						total += 1
						local aim = Creeps.get(target) and Creeps.get(target).root.Position or root.Position + Vector3.new(-10, 0, 0)
						Skills.use(A, slot, aim)
						if A:GetAttribute("CD_" .. slot) then
							cast += 1
						else
							print("не сработала способность " .. id .. " " .. slot .. v)
						end
					end
				end
				hum.Health = hum.MaxHealth
			end
		end
		Sight.floorY = floorY
		check("сработали все способности трёх классов (" .. cast .. " из " .. total .. ")", cast == total)
		check("способности ранили мобов (" .. math.floor(hpBefore) .. " -> " .. math.floor(campHp()) .. ")", campHp() < hpBefore)
		do
			-- одна астральная стрела по мобу 10 уровнем: урон 3,5 удара меча с бонусом мага
			A:SetAttribute("HeroClass", "mage")
			Skills.reset(A)
			Skills.pick(A, "Q", "A")
			Skills.pick(A, "W", "B")
			local c = Creeps.get(target)
			root.CFrame = CFrame.new(c.root.Position + Vector3.new(5, 0, 0))
			local before = c.hum.Health
			Skills.use(A, "W", c.root.Position)
			local want = 3.5 * Heroes.swordHit(A) * 1.2
			check(string.format("астральная стрела сняла %.0f из ожидаемых %.0f", before - c.hum.Health, math.min(want, before)),
				math.abs((before - c.hum.Health) - math.min(want, before)) < 1)
		end
		do
			-- посох мага: обычный удар достаёт издалека; меч Лиходея с того же места — нет
			local AttackEv = game:GetService("ReplicatedStorage"):FindFirstChild("HeroRemotes").Attack.OnServerEvent
			local live, liveHp = nil, 0
			for _, ch in ipairs(workspace:FindFirstChild("Creeps"):GetChildren()) do
				local cc = Creeps.get(ch)
				if cc and cc.hum.Health > liveHp then
					live, liveHp = ch, cc.hum.Health
				end
			end
			local c = live and Creeps.get(live)
			if c then
				local from = c.root.Position + Vector3.new(20, 0, 0)
				root.CFrame = CFrame.lookAt(from, Vector3.new(c.root.Position.X, from.Y, c.root.Position.Z))
				root.AssemblyLinearVelocity = Vector3.zero
				A:SetAttribute("HeroClass", "rogue")
				clock += 2
				local before = c.hum.Health
				AttackEv:__fire(A, "light", { live }, {})
				check("меч Лиходея с 20 стадов не достаёт", c.hum.Health == before)
				A:SetAttribute("HeroClass", "mage")
				clock += 2
				AttackEv:__fire(A, "light", { live }, {})
				check(string.format("посох мага бьёт с 20 стадов (%.0f -> %.0f)", before, c.hum.Health), c.hum.Health < before)
			end
			local wasClock = clock -- время матча этой проверкой не сдвигаем
			-- посох задевает двоих, третьим ударом троих: наблюдателям идёт один заряд и точки остальных задетых
			local pack = {}
			for _, ch in ipairs(workspace:FindFirstChild("Creeps"):GetChildren()) do
				local cc = Creeps.get(ch)
				if cc and #pack < 3 then
					table.insert(pack, { model = ch, c = cc, cf = cc.root.CFrame, hp = cc.hum.Health, max = cc.hum.MaxHealth })
				end
			end
			check("для веера посоха нашлись три моба", #pack == 3)
			local base = root.Position
			root.CFrame = CFrame.lookAt(base, base + Vector3.new(1, 0, 0))
			root.AssemblyLinearVelocity = Vector3.zero
			local list = {}
			for i, w in ipairs(pack) do
				w.c.root.CFrame = CFrame.new(base + Vector3.new(5 + 2 * i, 0, i - 2))
				w.c.hum.MaxHealth, w.c.hum.Health = 1e6, 1e6
				list[i] = w.model
			end
			A:SetAttribute("HeroClass", "mage")
			clock += 2
			for swing, hits in ipairs({ 2, 2, 3 }) do
				local from, hp = #__FIRED, {}
				for i, w in ipairs(pack) do
					hp[i] = w.c.hum.Health
				end
				AttackEv:__fire(A, "light", list, {})
				local shots, own, forks, aimed = {}, 0, nil, true
				for i = from + 1, #__FIRED do
					local f = __FIRED[i]
					if f.remote == "StaffBolt" and f.player == A then
						own += 1
					elseif f.remote == "StaffBolt" then
						shots[f.player] = (shots[f.player] or 0) + 1
						forks = f.args[5]
						aimed = aimed and f.args[1] == A and typeof(f.args[3]) == "Vector3" and (f.args[3] - pack[1].c.root.Position).Magnitude < 3
							and f.args[4] == (swing == 3)
					end
				end
				local hurt = 0
				for i, w in ipairs(pack) do
					hurt += w.c.hum.Health < hp[i] and 1 or 0
				end
				local once = next(shots) ~= nil
				for _, n in pairs(shots) do
					once = once and n == 1
				end
				check("посох, удар " .. swing .. ": задето " .. hurt .. " из " .. hits, hurt == hits)
				check("посох, удар " .. swing .. ": наблюдателю один заряд в ближнего, стрелку ничего", once and own == 0 and aimed)
				local near = type(forks) == "table" and #forks == hits - 1
				for i, p in ipairs(near and forks or {}) do
					near = near and (p - pack[i + 1].c.root.Position).Magnitude < 3
				end
				check("посох, удар " .. swing .. ": нити идут к остальным задетым", near)
				clock += require("Config").Hero.light.time + 0.05
			end
			for _, w in ipairs(pack) do
				w.c.root.CFrame, w.c.hum.MaxHealth, w.c.hum.Health = w.cf, w.max, w.hp
			end
			clock = wasClock
		end
		do
			-- мана: без маны способность не срабатывает, перезарядка не начинается
			A:SetAttribute("Mana", 5)
			local cdBefore = A:GetAttribute("CD_Q")
			clock += 30 -- перезарядка точно прошла
			Skills.use(A, "Q", root.Position + Vector3.new(-10, 0, 0))
			check("без маны способность не срабатывает", A:GetAttribute("CD_Q") == cdBefore)
			-- нажатие без маны не выбирает вариант за игрока (отчёт dot 59)
			local wasW = A:GetAttribute("Skill_W")
			A:SetAttribute("Skill_W", nil)
			Skills.use(A, "W", root.Position + Vector3.new(-10, 0, 0))
			check("нажатие без маны не закрепляет вариант способности", A:GetAttribute("Skill_W") == nil)
			A:SetAttribute("Skill_W", wasW)
			A:SetAttribute("Mana", nil)
		end
		check("выбранный вариант не меняется до конца матча", (function()
			Skills.pick(A, "Q", "B")
			return A:GetAttribute("Skill_Q") == "A"
		end)())
		-- карточки усилений: на 10 уровне положено 7, берём по одной из трёх
		local got = 0
		for _ = 1, 10 do
			local cards = A:GetAttribute("Cards")
			if not cards then
				break
			end
			local first = string.match(cards, "[^,]+")
			SkillEvent:__fire(A, "card", first)
			clock += 0.2
			got += 1
		end
		local taken = select(2, string.gsub(A:GetAttribute("Upgrades") or "", "[^,]+", ""))
		check("на 10 уровне взято 7 карточек усилений (" .. taken .. ")", taken == 7 and A:GetAttribute("Cards") == nil)
		do
			-- после итога матча развитие не меняется: ни карточка, ни вариант, ни первое применение (отчёт dot 247)
			A:SetAttribute("Cards", "powerQ")
			local cards, ups, wasW = "powerQ", A:GetAttribute("Upgrades"), A:GetAttribute("Skill_W")
			local wasClock = clock
			clock += 1
			A:SetAttribute("Skill_W", nil)
			workspace:SetAttribute("MatchOver", true)
			for _, ask in ipairs({ { "card", string.match(cards, "[^,]+") }, { "pick", "W", "B" }, { "use", "W", root.Position + Vector3.new(-10, 0, 0) } }) do
				clock += 0.2
				SkillEvent:__fire(A, table.unpack(ask))
			end
			check("после итога матча карточка не берётся", A:GetAttribute("Cards") == cards and A:GetAttribute("Upgrades") == ups)
			check("после итога матча вариант способности не закрепляется", A:GetAttribute("Skill_W") == nil)
			workspace:SetAttribute("MatchOver", nil)
			clock += 0.2
			SkillEvent:__fire(A, "pick", "W", "B")
			check("пока матч идёт, вариант выбирается", A:GetAttribute("Skill_W") == "B")
			A:SetAttribute("Skill_W", wasW)
			A:SetAttribute("Cards", nil)
			clock = wasClock -- дальше сценарий идёт по прежним часам
		end
		-- предмет из лавки: прибавка к здоровью доходит до героя
		local before = hum.MaxHealth
		A:SetAttribute("Item_boneAmulet", true)
		Heroes.applyStats(A)
		check("Костяной амулет добавил здоровья (" .. before .. " -> " .. hum.MaxHealth .. ")", hum.MaxHealth == before + 60)
		A:SetAttribute("Item_boneAmulet", nil)
		Heroes.applyStats(A)
		do
			-- опасности кэмпов (просьба ilias 21.12): лужа тьмы, сферы и обвал бьют героя, который в них стоит
			local CreepsM = require("Creeps")
			local CC = require("Config").Creeps
			local was = root.CFrame
			local seen = {}
			for _, camp in ipairs(CreepsM.campList()) do
				local H = CC.levels[camp.level].hazards
				if H and camp.side == A:GetAttribute("MatchSide") and #CreepsM.aliveIn(camp) > 0 then
					for _, m in ipairs(camp.members) do
						local c = CreepsM.get(m)
						if c then
							c.target = A
						end
					end
					hum.Health = hum.MaxHealth
					local list = { { player = A, root = root, character = body } }
					-- своё время боя: часы сценария не трогаем, иначе сдвинется весь матч
					local t = clock
					local hpBefore = hum.Health
					local marks = false
					local early = false -- сферы бьют, пока ещё бледные
					for k in pairs(H) do
						seen[k] = seen[k] or { hits = 0 }
					end
					for _ = 1, 200 do -- 20 секунд боя: герой стоит в центре кэмпа и не уходит
						t += 0.1
						local folder = workspace:FindFirstChild("CampHazards")
						marks = marks or (folder ~= nil and #folder:GetChildren() > 0)
						local hz = CreepsM.campHazard(camp)
						-- стоим там, где опаснее: на луже, если она есть, иначе в центре (там проходят сферы)
						local spot = camp.center
						if hz and hz.voids and hz.voids[1] then
							spot = Vector3.new(hz.voids[1].x, camp.center.Y, hz.voids[1].z)
						end
						if hz and hz.orbs and hz.orbs[1] then
							spot = hz.orbs[1].part.Position
						end
						root.CFrame = CFrame.new(spot.X, spot.Y + 1, spot.Z)
						CreepsM.hazardTick(camp, t, 0.1, list)
						local after = CreepsM.campHazard(camp)
						if after and after.orbsLive and t < after.orbsLive and hum.Health < hpBefore then
							early = true
						end
					end
					check("сферы кэмпа " .. camp.level .. " сначала предупреждают, потом бьют", not early)
					local lost = hpBefore - hum.Health
					for k in pairs(H) do
						seen[k].hits += lost
					end
					check(string.format("опасности кэмпа %d (%s) ранили героя, который в них стоял: -%.0f", camp.level, camp.kind, lost), lost > 0)
					check("метки опасностей лежат в CampHazards", marks)
					for _, m in ipairs(camp.members) do
						local c = CreepsM.get(m)
						if c then
							c.target = nil
						end
					end
					CreepsM.hazardTick(camp, t, 0.1, list)
					check("кэмп вышел из боя: опасности убраны", CreepsM.campHazard(camp) == nil)
					hum.Health = hum.MaxHealth
				end
			end
			check("проверены все три вида опасностей", seen.void ~= nil and seen.orbs ~= nil and seen.safe ~= nil)
			root.CFrame = was
		end
		do
			-- рывок кабана у горы (замечание ilias 22.12: пролетал сквозь гору к герою на ней)
			local CreepsM = require("Creeps")
			local Geo = require("MapGeo").new(require("Config"))
			local boar = nil
			for _, camp in ipairs(CreepsM.campList()) do
				for _, m in ipairs(camp.members) do
					local c = CreepsM.get(m)
					if c and c.spec.behavior == "charge" and not boar then
						boar = c
					end
				end
			end
			check("кабан для проверки рывка найден", boar ~= nil)
			local wasHero, wasBoar, wasHome, wasCenter = root.CFrame, boar.root.CFrame, boar.home, boar.camp.center
			-- (dx, dz) рывок из точки (x, z) к герою в 11 стадах; возвращает: был ли рывок, путь, насколько ушёл под землю, задел ли героя
			local bare -- удар ещё считается, а полосы на земле уже нет
			local function dash(x, z, dx, dz, aside) -- aside: на столько герой сошёл вбок после замаха
				local t = clock
				local lift = 3
				local at = Vector3.new(x, Geo.walkHeight(x, z) + lift, z)
				boar.root.CFrame = CFrame.new(at)
				boar.home, boar.camp.center = at, at
				boar.target, boar.returning, boar.stunUntil, boar.nextAttack = A, false, 0, 0
				boar.windupUntil, boar.dashUntil, boar.blockedAt = nil, nil, nil
				local hx, hz = x + dx * 11, z + dz * 11
				root.CFrame = CFrame.new(hx, Geo.walkHeight(hx, hz) + 3, hz)
				hum.Health = hum.MaxHealth
				local list = { { player = A, root = root, character = body } }
				local under, dashed = 0, false
				bare = false
				for _ = 1, 60 do
					t += 0.1
					CreepsM.think(boar, t, list)
					bare = bare or boar.dashUntil ~= nil and not (boar.lane and boar.lane.Parent)
					if aside and boar.windupUntil then
						root.CFrame = CFrame.new(hx + aside, root.Position.Y, hz)
					end
					if boar.dashUntil then
						dashed = true
						local lv = boar.dashPush
						if lv then
							boar.root.CFrame = boar.root.CFrame + lv.VectorVelocity * math.min(0.1, math.max(0, boar.dashUntil - t))
						end
						local p = boar.root.Position
						under = math.max(under, Geo.walkHeight(p.X, p.Z) + lift - p.Y)
					elseif dashed then
						break
					end
				end
				local p = boar.root.Position
				return dashed, math.sqrt((p.X - x) ^ 2 + (p.Z - z) ^ 2), under, boar.dashHit ~= nil and boar.dashHit[A] == true
			end
			-- ищем место у крутого склона и место на ровной земле
			local steep, flat = nil, nil
			for x = 60, 260, 5 do
				for z = -150, 150, 5 do
					local run = Geo.dashRun(x, z, 0, 1, 24)
					local rise = Geo.walkHeight(x, z + 11) - Geo.walkHeight(x, z)
					if not steep and run >= 3 and run < 7 and rise > 5 and rise < 10 then
						steep = { x, z, run }
					elseif not flat and run >= 24 and math.abs(rise) < 1 then
						flat = { x, z }
					end
				end
			end
			check("на карте есть крутой склон и ровное место для рывка", steep ~= nil and flat ~= nil)
			if steep and flat then
				local ok, len, under = dash(steep[1], steep[2], 0, 1)
				check(string.format("у горы кабан упёрся в склон: пробежал %.1f из 24, под землю ушёл на %.1f", len, under),
					ok and len <= steep[3] + 0.5 and under < 1.5)
				clock += 2 -- прошлый рывок уже ударил: повторный удар того же кабана сразу не считается
				local fired = #__FIRED
				local ok2, len2, under2, touched = dash(flat[1], flat[2], 0, 1, 2)
				clock -= 2
				check(string.format("на ровном месте рывок полный (%.1f) и задел героя на пути", len2),
					ok2 and len2 > 20 and under2 < 1.5 and touched)
				check("полоса кабана лагеря лежит, пока удар считается, и уходит вместе с ним", not bare and boar.lane == nil)
				local thrown = nil -- отброс героя: по ходу разбега (здесь +Z), а не навстречу кабану
				for n = #__FIRED, fired + 1, -1 do
					local f = __FIRED[n]
					if f.remote == "Knock" and f.data and f.data.velocity then
						thrown = f.data.velocity
						break
					end
				end
				local along = boar.dashDir
				check(string.format("кабан лагеря отбрасывает ровно по ходу разбега (%.2f, %.2f)", along.X, along.Z),
					thrown ~= nil and thrown.Z > 0 and math.abs(thrown.X * along.Z - thrown.Z * along.X) < 0.01)
			end
			-- пинг: кабан на сервере уже пробежал мимо, а игрок видел его рядом
			local base = boar.root.Position
			boar.trail = {}
			for i = 0, 5 do
				table.insert(boar.trail, { t = clock - 0.5 + i * 0.1, pos = base - Vector3.new(5.5 * (5 - i), 0, 0) })
			end
			local function was(ago)
				local p = CreepsM.wasAt(boar.model, clock, ago)
				return p and base.X - p.X
			end
			check("удар по кабану помнит, где он был для игрока", math.abs(was(0.25) - 13.75) < 0.1 and math.abs(was(9) - 22) < 0.1 and math.abs(was(0)) < 0.1)
			boar.trail = nil
			check("прошлого не помним: место одно, нынешнее", was(0.25) == nil)
			root.CFrame, boar.root.CFrame, boar.home, boar.camp.center = wasHero, wasBoar, wasHome, wasCenter
			boar.target, boar.windupUntil, boar.dashUntil, boar.dashPush, boar.blockedAt = nil, nil, nil, nil, nil
			boar.stunUntil, boar.nextAttack = 0, 0
			if boar.telegraph then
				boar.telegraph:Destroy()
				boar.telegraph = nil
			end
			hum.Health = hum.MaxHealth
		end
		do
			-- голем раскрылся после удара о землю: 2,5 с стоит и не бьёт, даже если герой отошёл; потом снова в бою
			local CreepsM = require("Creeps")
			local g = nil
			for _, camp in ipairs(CreepsM.campList()) do
				for _, m in ipairs(camp.members) do
					local c = CreepsM.get(m)
					g = g or c and c.spec.behavior == "slam" and c or nil
				end
			end
			check("голем для проверки найден", g ~= nil)
			local wasHero, wasGolem, wasNote = root.CFrame, g.root.CFrame, g.model:GetAttribute("WindupAt")
			local at = g.root.Position
			g.target, g.returning, g.stunUntil, g.nextAttack, g.nextThrow = A, false, 0, 0, 0
			g.windupUntil, g.special = nil, nil
			root.CFrame = CFrame.new(at + Vector3.new(0, 0, 12)) -- дальше 8: раньше сразу летел валун
			local list, walked, hit = { { player = A, root = root, character = body } }, false, nil
			g.exposedUntil = clock + 2.5
			for i = 1, 30 do
				local t = clock + i / 10
				CreepsM.think(g, t, list)
				local goal = rawget(g.hum, "__moveTo")
				walked = walked or t < g.exposedUntil and goal ~= nil and (goal - at).Magnitude > 1
				hit = hit or g.windupUntil and i / 10
			end
			check("раскрытый голем стоит на месте", not walked)
			do -- раскрытый голем: ×2 один на один, ×3 среди стаи
				local wasLevel, hp = g.camp.level, g.hum.Health
				local function open(level)
					g.camp.level, g.exposedUntil, g.hum.Health = level, clock + 1, g.hum.MaxHealth
					return CreepsM.damage(g.model, 10, A, Vector3.new(0, 0, 1), nil, nil, { skill = true })
				end
				local alone, boars, peak = open(3), open(4), open(7)
				check("урон по раскрытому голему ×2 / ×3 / ×3: " .. alone .. " " .. boars .. " " .. peak, alone == 20 and boars == 30 and peak == 30)
				g.camp.level, g.hum.Health, g.exposedUntil = wasLevel, hp, 0
			end
			check("отдохнул и снова бьёт: замах через " .. tostring(hit), hit and hit >= 2.45 and hit < 2.8)
			local aim = g.model:GetAttribute("ThrowAt")
			do -- удар по кругу: шаги, дошедшие до сервера чуть позже удара, засчитываются
				local special, windup, spot, was = g.special, g.windupUntil, root.CFrame, clock
				-- z — где сервер видит героя в миг удара и через столько-то секунд
				local function slam(z, after, wait)
					clock += 2 -- прошлый удар уже не защищает
					g.special, g.strikePos, g.exposedUntil, g.late = nil, at, 0, nil
					g.windupUntil = clock
					local function struck() -- здоровье не показатель: удар мог принять щит. После удара голема второй сразу не проходит
						return Heroes.damageHero(A, 0, g.model, at, { knock = "none" }) == "immune"
					end
					root.CFrame = CFrame.new(at + Vector3.new(0, 0, z))
					CreepsM.think(g, clock, list)
					assert(#(g.late or {}) == (z <= 9 and 1 or 0), "в круге не тот герой")
					CreepsM.think(g, clock + 0.1, list) -- шаги ещё в пути
					root.CFrame = CFrame.new(at + Vector3.new(0, 0, after))
					CreepsM.think(g, clock + wait, list)
					return struck()
				end
				check("голем: вышел из круга, а сервер узнал через 0,2 с — цел", not slam(7, 10.2, 0.21))
				check("голем: остался в круге — удар прошёл", slam(7, 8, 0.21))
				check("голем: вбежал после удара — цел", not slam(10, 7, 0.21))
				check("голем: ждёт не дольше положенного", g.late == nil or #g.late == 0)
				g.special, g.windupUntil, root.CFrame, hum.Health, clock = special, windup, spot, hum.MaxHealth, was
			end
			check("голем бросает валун в свой круг", g.special == "throw" and aim and Vector3.new(aim.X - root.Position.X, 0, aim.Z - root.Position.Z).Magnitude < 0.1)
			g.model:SetAttribute("WindupAt", wasNote)
			g.target, g.windupUntil, g.special, g.nextAttack, g.nextThrow, g.exposedUntil = nil, nil, nil, 0, nil, 0
			if g.telegraph then
				g.telegraph:Destroy()
				g.telegraph = nil
			end
			root.CFrame, g.root.CFrame, hum.Health = wasHero, wasGolem, hum.MaxHealth
		end
		do
			-- куски реликвии при смерти остаются у героя (решение ilias 21.12)
			A:SetAttribute("Shards", 5)
			Heroes.dropPocket(A, root.Position)
			check("после смерти куски реликвии у героя", A:GetAttribute("Shards") == 5)
			A:SetAttribute("Shards", 0)
		end
		do
			-- продажа гоблину за полцены (просьба ilias)
			local side = A:GetAttribute("MatchSide")
			local g = Heroes.goblinPosition(side)
			local was = root.CFrame
			root.CFrame = CFrame.new(g + Vector3.new(3, 2, 0))
			local cls = A:GetAttribute("HeroClass")
			local item
			for _, it in ipairs(require("Config").Goblin.items) do
				if it.class == cls and not item then
					item = it
				end
			end
			A:SetAttribute("Shards", item.price)
			A:SetAttribute("AtBase", true) -- гоблин стоит на базе: вещь сразу на герое
			check("покупка у гоблина прошла", Heroes.buy(A, item.id) == nil and A:GetAttribute("Item_" .. item.id) == true and A:GetAttribute("Shards") == 0)
			local why, refund = Heroes.sell(A, item.id)
			check(string.format("продажа вернула половину цены (%s, +%s из %d)", tostring(why), tostring(refund), item.price),
				why == nil and refund == math.floor(item.price / 2) and A:GetAttribute("Shards") == refund and A:GetAttribute("Item_" .. item.id) == nil)
			check("второй раз то же не продать", Heroes.sell(A, item.id) ~= nil and A:GetAttribute("Shards") == refund)
			check("Рога в лавке больше нет", Heroes.buy(A, "horn") ~= nil)
			A:SetAttribute("AtBase", nil)
			A:SetAttribute("Shards", 0)
			Heroes.applyStats(A)
			root.CFrame = was
		end
		-- Защита линий: пушки за внешними башнями, «Укрепить» на каждой башне
		local arenaF = workspace:FindFirstChild("Arena")
		local cannons, forts, myCannon, myFort = 0, 0, nil, nil
		local mySide = A:GetAttribute("MatchSide")
		for _, d in ipairs(arenaF:GetDescendants()) do
			if d.ClassName == "ProximityPrompt" then
				if d.Name == "Cannon" then
					cannons += 1
					if d:GetAttribute("Side") == mySide and d:GetAttribute("Lane") == 2 then
						myCannon = d
					end
				elseif d.Name == "Fortify" then
					forts += 1
					if d:GetAttribute("Side") == mySide then
						myFort = d
					end
				end
			end
		end
		check("на каждой внешней башне своя пушка: 12 пушек и 24 кнопки «Укрепить» (" .. cannons .. ", " .. forts .. ")", cannons == 12 and forts == 24)
		local PPS = game:GetService("ProximityPromptService")
		local groundY = require("MapGeo").new(require("Config")).heightAt(myCannon.Parent.Position.X, myCannon.Parent.Position.Z)
		local cannonModel = myCannon.Parent.Parent
		check("пушка — часть башни (" .. tostring(cannonModel.Parent and cannonModel.Parent.Name) .. ")",
			cannonModel.Parent ~= nil and (cannonModel.Parent.Name == "Tower" or cannonModel.Parent.Name == "GateTower"))
		-- кнопку сервер принимает только у живого героя рядом с ней (отчёт тестера 28)
		local function press(prompt)
			local r = A.Character:FindFirstChild("HumanoidRootPart")
			if A:GetAttribute("Gunner") == nil then
				r.CFrame = CFrame.new((prompt.Parent.WorldPosition or prompt.Parent.Position) + Vector3.new(0, 1, 0))
			end
			PPS.PromptTriggered:__fire(prompt, A)
		end
		do
			local r = A.Character:FindFirstChild("HumanoidRootPart")
			r.CFrame = CFrame.new(myCannon.Parent.Position + Vector3.new(0, 0, 40))
			PPS.PromptTriggered:__fire(myCannon, A)
			check("издалека за пушку не сесть", A:GetAttribute("Gunner") == nil)
		end
		press(myCannon)
		local rA = A.Character:FindFirstChild("HumanoidRootPart")
		check("Аня села за пушку центральной линии", A:GetAttribute("Gunner") == 2)
		check("у занятой пушки всем видно «Занято», а чья она — в GunnerId",
			myCannon.ActionText == "Занято" and A.UserId ~= nil and myCannon:GetAttribute("GunnerId") == A.UserId)
		local blade = A.Character:FindFirstChild("HeroSword") and A.Character.HeroSword:FindFirstChild("Blade")
		check("за пушкой меч спрятан", blade == nil or blade.Transparency == 1)
		check("и поднялась на балкон башни (" .. math.floor(rA.Position.Y - groundY) .. " над землёй)", rA.Position.Y - groundY > 9)
		check("балкон снаружи башни со стороны врага", cannonModel:FindFirstChild("Balcony") ~= nil)
		press(myCannon)
		check("и встала из-за пушки", A:GetAttribute("Gunner") == nil)
		check("пушка снова свободна для всех", myCannon:GetAttribute("GunnerId") == nil and myCannon.ActionText == "Сесть за пушку")
		check("встала — меч снова виден", blade == nil or blade.Transparency == 0)
		check("и спустилась к двери башни (" .. math.floor(rA.Position.Y - groundY) .. ")", rA.Position.Y - groundY < 6)
		-- сидела за пушкой, а её перенесли к алтарю (начало хода): якорь снят, Аня может ходить
		press(myCannon)
		local rootA = A.Character:FindFirstChild("HumanoidRootPart")
		check("за пушкой герой на якоре", A:GetAttribute("Gunner") == 2 and rootA.Anchored == true)
		require("Heroes").teleport(A, CFrame.new(rootA.Position + Vector3.new(0, 0, 60)))
		check("перенос поднимает героя из-за пушки и снимает якорь", A:GetAttribute("Gunner") == nil and rootA.Anchored == false)
		check("после переноса нет метки «переносится»", A:GetAttribute("Teleporting") == nil)
		-- пока героя переносят (ждём подгрузку мира), сесть за пушку нельзя
		A:SetAttribute("Teleporting", true)
		press(myCannon)
		check("во время переноса за пушку не сесть", A:GetAttribute("Gunner") == nil and rootA.Anchored == false)
		A:SetAttribute("Teleporting", nil)
		-- кнопка «Встать» на экране
		press(myCannon)
		game:GetService("ReplicatedStorage"):FindFirstChild("BattleRemotes").LeaveCannon.OnServerEvent:__fire(A)
		check("кнопка «Встать» поднимает из-за пушки", A:GetAttribute("Gunner") == nil and rootA.Anchored == false)
		do -- точка кнопки в 6 стадах над землёй башни; место точки в мире заглушка не считает
			local at, tower = myFort.Parent, myFort.Parent.Parent
			at.WorldPosition = tower.Position + at.Position
			check("кнопка «Укрепить» невысоко над землёй", math.abs(at.WorldPosition.Y - (tower.Position.Y - tower.Size.Y / 2) - 6) < 0.01)
		end
		press(myFort)
		check("башня укреплена, кнопка ждёт перезарядки", myFort.Enabled == false)
		-- живой тест в Studio: стоило игроку сесть за пушку, матч обрывался («bot is not a valid member of Player»)
		press(myCannon)
		local sat = A:GetAttribute("Gunner") == 2
		at(3, function()
			-- за эти секунды сервер не раз прогнал пушки: матч не оборвался
			check("игрок сел за пушку, и матч не оборвался", sat and A:GetAttribute("MatchSide") ~= nil)
			game:GetService("ReplicatedStorage"):FindFirstChild("BattleRemotes").LeaveCannon.OnServerEvent:__fire(A)
		end)
		-- Солдаты: меч и способности бьют вражеских солдат вполсилы
		local prov = Heroes.soldierProvider()
		local enemy
		for _, d in ipairs(arenaF:GetDescendants()) do
			if d:GetAttribute("Soldier") and d:GetAttribute("Side") ~= mySide and prov.get(d) then
				enemy = d
				break
			end
		end
		check("на линии есть вражеский солдат", enemy ~= nil)
		if enemy then
			local info = prov.get(enemy)
			local before = info.hum.Health
			local friendOk = true
			for _, d in ipairs(arenaF:GetDescendants()) do
				if d:GetAttribute("Soldier") and d:GetAttribute("Side") == mySide and prov.get(d) then
					friendOk = prov.damage(d, 5, A, Vector3.xAxis, false) == 0
					break
				end
			end
			check("свой солдат от героя не получает урона", friendOk)
			A:SetAttribute("HeroClass", "mage")
			Skills.reset(A)
			Skills.pick(A, "Q", "A")
			Skills.pick(A, "W", "B")
			root.CFrame = CFrame.new(info.root.Position + Vector3.new(4, 0, 0))
			Skills.use(A, "W", info.root.Position)
			local after = prov.get(enemy) and prov.get(enemy).hum.Health or 0
			-- сила способности — от её ранга: удар меча того уровня, где получен ранг (не от уровня героя)
			local Cfg = require("Config")
			local Lv = require("HeroLevels").new(Cfg)
			local r = Lv.rank("W", A:GetAttribute("HeroLevel") or 1)
			local base = Lv.swordDamage(Cfg.HeroClasses.ranks.W[r])
			local want = math.min(before, Lv.byRank(Cfg.HeroClasses.mage.W.B.hits, r) * base * 1.2 * Cfg.HeroLevels.soldierMult)
			check(string.format("стрела по солдату сняла %.0f из ожидаемых %.0f (вполсилы)", before - after, want), math.abs((before - after) - want) < 1)
		end
		do
			-- Рог: запрос клиента, пока он закрыт, ничего не делает; открыт — трубит один раз и уходит на перезарядку
			local horn = game:GetService("ReplicatedStorage"):FindFirstChild("BattleRemotes").Horn.OnServerEvent
			local Sim, side, realClock = SERVER_SIM, A:GetAttribute("MatchSide"), os.clock
			local later = 0
			os.clock = function()
				return realClock() + later
			end
			local function ask()
				later += 1
				horn:__fire(A)
				return A:GetAttribute("CD_Horn")
			end
			check("закрытый Рог по запросу клиента не трубит", ask() == nil and A:GetAttribute("HornOpen") == nil)
			local keep = Sim.hornOpen
			Sim.hornOpen = function(_, s)
				return s == side
			end
			local ready = ask()
			check("открытый Рог протрубил, перезарядка пошла", ready ~= nil and A:GetAttribute("HornOpen") == true
				and math.abs(ready - workspace:GetServerTimeNow() - require("Config").LaneDefense.horn.cooldown) < 5)
			check("своей стороне пришло сообщение", string.find(last("State", A).message, "Рог протрубил", 1, true) ~= nil)
			check("второй раз до конца перезарядки не трубит", ask() == ready)
			Sim.hornOpen = keep
			os.clock = realClock
		end
		do
			-- передышка: ворота закрыты, герой вне базы возвращается к своему алтарю
			local hb = game:GetService("RunService").Heartbeat
			local side = A:GetAttribute("MatchSide")
			root.CFrame = CFrame.new(0, root.Position.Y, 0) -- середина карты, далеко от обеих баз
			hb:__fire(0.2)
			check("без закрытых ворот героя с поля не уносит", math.abs(root.Position.X) < 1)
			workspace:SetAttribute("GatesLocked", true)
			hb:__fire(0.2)
			local x = root.Position.X
			check(string.format("в передышку герой вне базы возвращён к своему алтарю (x=%.0f)", x),
				side ~= nil and math.abs(x) > 100 and (x < 0) == (side == 1))
			local told = false
			for _, f in ipairs(__FIRED) do
				if f.player == A and type(f.data) == "table" and string.find(f.data.note or "", "ворота закрыты") then
					told = true
				end
			end
			check("герою сказали, что ворота закрыты", told)
			workspace:SetAttribute("GatesLocked", nil)
		end
		do
			-- золото уходит в казну само на своей базе, вдали от сундука тоже, а на поле нет (решение ilias 27.12.2026)
			local hb = game:GetService("RunService").Heartbeat
			local side, was, onDeposit, gave = A:GetAttribute("MatchSide"), root.CFrame, Heroes.onDeposit, 0
			local Map = require("Config").Map
			local dir = side == 1 and 1 or -1
			Heroes.onDeposit = function(_, s, n)
				gave += s == side and n or 0
			end
			A:SetAttribute("Pocket", 30)
			root.CFrame = CFrame.new(-dir * 60, root.Position.Y, 0)
			hb:__fire(0.5)
			check("на своей половине карты вне базы золото остаётся в кармане", gave == 0 and A:GetAttribute("Pocket") == 30 and A:GetAttribute("Depositing") == nil)
			root.CFrame = CFrame.new(dir * (Map.CastleX - 60), root.Position.Y, 0)
			hb:__fire(0.5)
			check("в чужом замке золото не сдаётся", gave == 0)
			root.CFrame = CFrame.new(-dir * (Map.CastleX - Map.CastleApothem + 6), root.Position.Y, 0)
			hb:__fire(0.25)
			check("у ворот своей базы золото пошло в казну само (" .. gave .. ")", gave > 0 and A:GetAttribute("Depositing") == "near" and A:GetAttribute("AtBase") == true)
			for _ = 1, 8 do
				hb:__fire(0.25)
			end
			check("карман сдан целиком и ровно один раз (" .. gave .. ")", gave == 30 and A:GetAttribute("Pocket") == 0 and A:GetAttribute("Depositing") == nil)
			-- погиб с золотом: половина падает, остаток дома уходит в казну
			A:SetAttribute("Pocket", 20)
			Heroes.dropPocket(A, Vector3.new(0, root.Position.Y, 0))
			local left = A:GetAttribute("Pocket")
			for _ = 1, 8 do
				hb:__fire(0.25)
			end
			check("после гибели половина золота выпала, остаток сдан дома", left == 10 and gave == 40 and A:GetAttribute("Pocket") == 0)
			-- лавка: купить можно вдали, вещь ждёт на базе; в списке один предмет, он покупается сам (правило ilias)
			local cls, items = A:GetAttribute("HeroClass"), {}
			for _, it in ipairs(require("Config").Goblin.items) do
				if it.class == cls then
					table.insert(items, it)
				end
			end
			local home = root.CFrame
			root.CFrame = CFrame.new(0, root.Position.Y, 0)
			A:SetAttribute("Shards", 0)
			hb:__fire(0.2)
			check("без реликвий не купить", Heroes.buy(A, items[1].id) ~= nil)
			check("в списке один предмет: новый заменил прежний", Heroes.wish(A, items[3].id) == nil and Heroes.wish(A, items[1].id) == nil
				and A:GetAttribute("Wish") == items[1].id)
			check("повторное нажатие снимает отметку", Heroes.wish(A, items[1].id) == nil and A:GetAttribute("Wish") == nil)
			check("неизвестный товар в список не берут", Heroes.wish(A, "horn") ~= nil)
			Heroes.wish(A, items[1].id)
			hb:__fire(0.2)
			check("реликвий мало: предмет остаётся в списке", A:GetAttribute("Wish") == items[1].id and A:GetAttribute("Stash") == nil)
			A:SetAttribute("Shards", items[1].price + items[2].price + 1)
			hb:__fire(0.2)
			check("реликвий хватило: купилось само и лежит на базе", A:GetAttribute("Wish") == nil and A:GetAttribute("Stash") == items[1].id
				and A:GetAttribute("Item_" .. items[1].id) == nil and A:GetAttribute("Shards") == items[2].price + 1)
			check("вдали покупается и второй предмет, и зелье", Heroes.buy(A, items[2].id) == nil and Heroes.buy(A, "potion") == nil and A:GetAttribute("Shards") == 0)
			A:SetAttribute("Shards", 99)
			check("купленное на базе второй раз не продают", Heroes.buy(A, items[1].id) ~= nil)
			local potions = A:GetAttribute("Potions") or 0
			root.CFrame = home
			hb:__fire(0.2)
			check("пришёл на базу: всё на герое", A:GetAttribute("Stash") == nil and A:GetAttribute("Item_" .. items[1].id) == true
				and A:GetAttribute("Item_" .. items[2].id) == true and A:GetAttribute("Potions") == potions + 1)
			workspace:SetAttribute("MatchOver", true)
			A:SetAttribute("Stash", items[2].id)
			hb:__fire(0.25)
			hb:__fire(0.25)
			check("после падения Цитадели вещи с базы уже не выдаются", A:GetAttribute("Stash") == items[2].id)
			workspace:SetAttribute("MatchOver", nil)
			A:SetAttribute("Stash", nil)
			check("на базе вещь сразу на герое", Heroes.buy(A, items[3].id) == nil and A:GetAttribute("Item_" .. items[3].id) == true and A:GetAttribute("Stash") == nil)
			Heroes.buy(A, items[4].id)
			local goblin = require("Config").Goblin
			local most = goblin.maxItems
			goblin.maxItems = 4 -- предел, если его вернут, держится
			check("предел мест: лишнюю вещь не взять", Heroes.buy(A, items[5].id) ~= nil and Heroes.wish(A, items[5].id) ~= nil)
			goblin.maxItems = most
			local all = true
			for i, it in ipairs(items) do
				all = (i < 5 or Heroes.buy(A, it.id) == nil) and A:GetAttribute("Item_" .. it.id) == true and all
			end
			check("помещаются все вещи класса (правило ilias)", all)
			for _, it in ipairs(items) do
				A:SetAttribute("Item_" .. it.id, nil)
			end
			A:SetAttribute("Potions", potions)
			A:SetAttribute("Shards", 0)
			Heroes.onDeposit = onDeposit
			A:SetAttribute("AtBase", nil)
			A:SetAttribute("Pocket", 0) -- выпавшую половину герой подобрал, проходя мимо
			Heroes.applyStats(A)
			root.CFrame = was
		end
		Skills.reset(A)
		A:SetAttribute("HeroClass", "mage")
		A.Character = nil
		body:Destroy()
	end)
	-- герой числится в матче, а перенос к алтарю сорвался (сменился ход): сервер забирает его из лобби сам
	do
		local body
		at(76, function()
			-- модели для живых сценок на карточках прокачки: все бойцы обеих сторон
			local cards, missing = game:GetService("ReplicatedStorage"):FindFirstChild("CardModels"), {}
			for side = 1, 2 do
				for class in pairs(require("Config").Classes) do
					local model = cards and cards:FindFirstChild(side .. "_" .. class)
					if not (model and model.PrimaryPart and model:GetAttribute("Kind") and model:GetAttribute("Pieces") == #model:GetDescendants()
						and cards:GetAttribute("Models") == #cards:GetChildren()) then
						table.insert(missing, side .. "_" .. class)
					end
				end
			end
			check("модели для карточек прокачки: не хватает " .. #missing, #missing == 0)
			body = Instance.new("Model")
			local hum = Instance.new("Humanoid")
			hum.MaxHealth, hum.Health = 100, 100
			hum.Parent = body
			local root = Instance.new("Part")
			root.Name = "HumanoidRootPart"
			root.CFrame = CFrame.new(workspace:FindFirstChild("LobbySpawn").Position + Vector3.new(0, 4, 300)) -- далеко за стеной лобби
			root.Parent = body
			body.PrimaryPart = root
			body.Parent = workspace
			A.Character = body
		end)
		at(79, function()
			check("герой из матча не остаётся вне поля боя", A:GetAttribute("MatchSide") ~= nil and math.abs(body.PrimaryPart.Position.X) < 400)
			A.Character = nil
			body:Destroy()
		end)
	end
	at(62, function()
		-- казна сама не пополняется: уровень армии только от сданного золота
		local s = last("State", A)
		check("без сдачи золота казна пуста (" .. tostring(s.army and s.army.treasury) .. ")", s.army ~= nil and (s.army.treasury or 0) == 0 and s.army.choice == nil)
		require("Heroes").onDeposit(A, A:GetAttribute("MatchSide"), 30)
	end)
	at(66, function()
		-- Аня сдала 30 золота: открылся выбор 2 уровня
		local s = last("State", A, function(d) return d.army and d.army.choice ~= nil end)
		check("взнос Ани посчитан за ней, решений ещё нет", s ~= nil and s.gave == 30 and s.votes == 0)
		check("Ане открылся выбор решения", s ~= nil and s.army.choice.level == 2 and #s.army.choice.options == 3)
		local id = last("State", A).matchId
		ArmyChoice:__fire(A, 2, id + 1)
		check("выбор с чужим номером матча не принят", (last("State", A).army.choice or {}).myVote == nil)
		ArmyChoice:__fire(A, 2, id, 3)
		check("голос за другой уровень армии не принят", (last("State", A).army.choice or {}).myVote == nil)
		clock += 1
		workspace:SetAttribute("MatchOver", true)
		ArmyChoice:__fire(A, 2, id, 2)
		workspace:SetAttribute("MatchOver", nil)
		clock += 1
		check("голос после итога матча не принят", (last("State", A).army.choice or {}).myVote == nil)
		check("непринятые голоса решением не считаются", last("State", A).votes == 0)
		ArmyChoice:__fire(A, 2, id, 2)
	end)
	-- Боря выйдет при открытом выборе: решать за его армию должен бот, а не первая карточка
	local botPicked = nil
	at(68, function()
		require("Heroes").onDeposit(B, B:GetAttribute("MatchSide"), 30)
		local BotHeroM = require("BotHero")
		local pick = BotHeroM.pick
		BotHeroM.pick = function(m, side, level, theirs)
			local got = pick(m, side, level, theirs)
			botPicked = botPicked or { side = side, level = level, got = got }
			return got
		end
	end)
	at(75, function()
		local said = last("State", A, function(d) return string.find(d.message or "", "Осадный натиск. Урон по зданиям: теперь 1.", 1, true) ~= nil end)
		check("новость об уровне называет решение и очки", said ~= nil)
		check("решение Ани посчитано за ней", last("State", A).votes == 1)
		check("за вышедшего при открытом выборе решил бот", botPicked ~= nil and botPicked.side == 2 and botPicked.level == 2 and botPicked.got ~= nil)
	end)
	at(70, function()
		local a = last("State", A).army
		check("армия Ани выросла до 2 уровня с выбранным вариантом", a.level == 2 and a.picks[2] == 2 and a.choice == nil)
		check("Ане сказали про новый уровень", string.find(last("State", A).message or "", "2 уровень") ~= nil)
		Lobby:__fire(B, "leave", last("State", B).matchId - 1)
		check("выход с номером прошлого матча не сработал", last("State", B).phase ~= "ended")
		clock += 1
		local before = #__FIRED
		Lobby:__fire(C, "hello")
		check("на hello сервер ответил только отправителю", #__FIRED == before + 1 and __FIRED[#__FIRED].player == C)
		clock += 1
		Lobby:__fire(C, "bot", "hard")
		check("повтор заявки не меняет место Вики в очереди", last("Lobby", C).position == 1 and #__FIRED == before + 2)
		clock += 1
		Lobby:__fire(B, "leave", last("State", B).matchId)
		check("Боре пришёл конец матча", last("State", B).phase == "ended")
		check("Ане сказали, что соперник вышел", string.find(last("State", A).message or "", "вышел") ~= nil and last("State", A).vsBot == true)
		check("Боря снова в лобби", last("Lobby", B).status == "idle")
		local bot = workspace:FindFirstChild("BotHero2")
		check("за базу Бори встал герой бота", bot ~= nil and bot:GetAttribute("Side") == 2)
		local brain = require("BotHero").brain(2)
		botStart = brain and Vector3.new(brain.pos.x, 0, brain.pos.z)
		botArmyAt70 = last("State", A).enemyArmyLevel or 1
	end)
	at(160, function()
		-- передышка перед 2 ходом: ворота закрыты, герой бота стоит на своей базе
		local brain = require("BotHero").brain(2)
		check("в передышку ворота закрыты", workspace:GetAttribute("BattleTurn") == 2 and workspace:GetAttribute("GatesLocked") == true)
		check(string.format("в передышку герой бота у своего алтаря (x=%.0f)", brain and brain.pos.x or 0), brain ~= nil and brain.pos.x > 200)
	end)
	at(140, function()
		-- третья волна первого хода: кэмпы, которые бот зачистил, и в мире пусты (вернутся со следующим ходом)
		local brain = require("BotHero").brain(2)
		local cleared, match = 0, true
		for i, c in ipairs(require("Creeps").campsOf(2)) do
			if c.clearedAt then
				cleared += 1
			end
			if brain and not brain.camps[i].alive and #require("Creeps").aliveIn(c) > 0 then
				match = false
			end
		end
		check("бот зачистил свои кэмпы в мире (" .. cleared .. ")", cleared >= 1)
		check("кэмпы, зачищенные ботом, в мире пусты", match)
		-- новые бойцы названы, когда вышли с волной, а не вместе с уровнем армии (отчёт dot 374)
		local level, fielded
		for i, f in ipairs(__FIRED) do
			if f.remote == "State" and f.player == A and f.data.army then
				level = level or f.data.army.level == 2 and f.data.wave or nil
				for _, item in ipairs(f.data.news or {}) do
					fielded = fielded or item.text == "У нас в бою осадные орудия!" and f.data.wave or nil
				end
			end
		end
		check("орудия названы с волной, в которой вышли (" .. tostring(level) .. ", " .. tostring(fielded) .. ")", level ~= nil and fielded == level + 1)
	end)
	at(150, function()
		-- бот уходит вперёд по армии: Аня отстаёт к началу 2 хода. Лёгкий сам отставшего не обгоняет (noLeadBehind,
		-- проверено в tests/army.luau), поэтому до начала 2 хода правило выключено
		require("Config").Bot.levels.easy.noLeadBehind = false
		require("BotHero").brain(2).hooks.deposit(40)
	end)
	at(201, function()
		-- золота впервые хватило на уровень: одна подсказка, а не на каждую монету
		local HeroesM = require("Heroes")
		local notes, was, pocket = {}, HeroesM.notify, HeroesM.pocket(A)
		HeroesM.notify = function(p, text)
			if p == A then
				table.insert(notes, text)
			end
		end
		local army = last("State", A).army
		local need = army.nextPrice - army.treasury - pocket
		HeroesM.addPocket(A, need - 1)
		local early = #notes
		HeroesM.addPocket(A, 1)
		HeroesM.addPocket(A, 1)
		HeroesM.notify = was
		check("хватило на уровень армии: сказали один раз (" .. tostring(notes[1]) .. ")",
			early == 0 and #notes == 1 and string.find(notes[1], "3 уровень армии", 1, true) ~= nil)
		A:SetAttribute("Pocket", pocket)
	end)
	at(200, function()
		require("Config").Bot.levels.easy.noLeadBehind = true
		local s = last("State", A)
		check(string.format("отставшей Ане в начале хода сказали, сколько золота до усиления (армия %d против %d: %s)",
			s.army.level, s.enemyArmyLevel, tostring(s.message)),
			s.turn == 2 and s.army.level < s.enemyArmyLevel and string.find(s.message, "Враг впереди. До 3 уровня армии", 1, true) ~= nil
				and string.find(s.message, "лагерь «", 1, true) ~= nil)
		check("в новостях боя тот же личный совет", #s.news > 0 and s.news[#s.news].text == s.message)
	end)
	at(250, function()
		local bot = workspace:FindFirstChild("BotHero2")
		local brain = require("BotHero").brain(2)
		sampleBot()
		local moved = botFar
		print(string.format("-- лобби: бот за Борю: уровень героя %d, кэмпов %d, сдал в казну %d", brain.level, brain.stats.camps, brain.stats.deposited))
		check(string.format("герой бота ушёл от алтаря (%d стадов)", math.floor(moved)), moved > 20)
		local title = nil
		for _, d in ipairs(bot and bot:GetDescendants() or {}) do
			if d.Name == "Title" then
				title = d
			end
		end
		check("над героем бота подпись со сложностью и уровнем: против новичка Лёгкий", title ~= nil and string.find(title.Text, "Лёгкий") ~= nil)
	end)
	-- настоящая земля выше расчётной: герой бота стоит подошвами на ней, а не по пояс в ней (Studio, 905a91c)
	do
		local GroundM = require("Ground")
		local plain = GroundM.y
		at(251, function()
			GroundM.y = function(x, z)
				return plain(x, z) + 2.1
			end
		end)
		at(252, function()
			game:GetService("RunService").Heartbeat:__fire(0.2) -- фигура доходит туда, куда её поставил шаг матча
			local bot = workspace:FindFirstChild("BotHero2")
			local root = bot and bot:FindFirstChild("HumanoidRootPart")
			local hip = bot and bot:GetAttribute("Hip") or 0
			local gap = root and root.Position.Y - hip - GroundM.y(root.Position.X, root.Position.Z) or -99
			check(string.format("герой бота стоит на настоящей земле (зазор %.2f, рост до корня %.2f)", gap, hip), hip > 1 and math.abs(gap) < 0.1)
			GroundM.y = plain
		end)
	end
	at(257, function()
		-- башни своей линии падают: защитник узнаёт, какая линия, сколько осталось и что ворота открыты
		local side = A:GetAttribute("MatchSide")
		local seen = {}
		for lane = 1, 2 do
			for _, t in ipairs(lastMatch.towers[side][lane]) do
				SERVER_SIM.hurt(lastMatch, t, 1e9)
				table.insert(seen, lastMatch.messages[side])
			end
		end
		check("пала своя башня: сказали линию и сколько осталось (" .. tostring(seen[1]) .. " " .. tostring(seen[3]) .. ")",
			seen[1] == "Верх: ваша башня пала, осталось 3." and seen[3] == "Верх: ваша башня пала, осталось 1.")
	end)
	at(259, function()
		-- клиенту приходят все четыре по порядку с растущими номерами, а не только последнее
		local news = last("State", A).news
		local grow = #news == 4
		for i = 2, #news do
			grow = grow and news[i].n == news[i - 1].n + 1
		end
		check("новости боя: четыре по порядку (" .. tostring(news[1] and news[1].text) .. ")",
			grow and news[1].text == "Центр: ваша башня пала, осталось 3.")
		local foe = lastMatch.messages[3 - A:GetAttribute("MatchSide")]
		check("двое ворот открылись разом: одно сообщение обеим сторонам (" .. tostring(news[4].text) .. " " .. tostring(foe) .. ")",
			news[4].text == "Верх, Центр: ваши ворота открыты! Защищайте Цитадель." and string.find(foe, "ворота врага открыты", 1, true) ~= nil)
	end)
	at(260, function()
		check("матч Ани продолжается против бота", last("Lobby", A).status == "playing")
		-- Аня выходит из игры
		table.remove(list, table.find(list, A))
		A.Parent = nil
		PlayersService.PlayerRemoving:__fire(A)
	end)
	-- матч Вики с ботом «затянулся» уже к 3 ходу: берсерк приходит раньше, чем в игре
	local berserk, sparks = require("Config").Army.berserk, { 0, 0 }
	local berserkFrom = berserk.from
	at(262, function()
		berserk.from = 3
	end)
	for t = 270, 900, 10 do
		at(t, function()
			-- искры появляются только с хода берсерка: до него мир не перебираем
			if (workspace:GetAttribute("BattleTurn") or 0) < 3 or (sparks[1] > 0 and sparks[2] > 0) then
				return
			end
			for _, d in ipairs(workspace:GetDescendants()) do
				local model = d.Name == "Berserk" and d:FindFirstAncestorOfClass("Model")
				local side = model and model:GetAttribute("Side")
				if side then
					sparks[side] += 1
				end
			end
		end)
	end
	Lobby:__fire(B, "pvp")
	-- сюда управление возвращается, когда доиграны оба матча: Ани с Борей (прерван) и Вики с ботом
	local cEnd = last("State", C, function(d) return d.phase == "ended" end)
	check("после ухода Ани арена освободилась и Вика сыграла с ботом", cEnd ~= nil and cEnd.result ~= nil)
	berserk.from = berserkFrom
	local rage = last("State", C, function(d) return d.turn == 3 and string.find(d.message or "", "Берсерк", 1, true) ~= nil end)
	check("затянувшийся матч: игроку сказали про берсерк (" .. tostring(rage and rage.message) .. ")",
		rage ~= nil and string.find(rage.message, "по бойцам ×1,5, по зданиям ×2.", 1, true) ~= nil and rage.berserk == true and utf8.len(rage.message) <= 95)
	check("искры берсерка у бойцов обеих сторон (" .. sparks[1] .. " и " .. sparks[2] .. ")", sparks[1] > 0 and sparks[2] > 0)
	check("Вика играла против бота", last("State", C).vsBot == true)
	check("Вика выбрала сложного бота", last("State", C, function(d) return d.botLevel ~= nil end) ~= nil
		and last("State", C, function(d) return d.botLevel ~= nil end).botLevel == "Сложный")
	check("после матча героя бота нет", workspace:FindFirstChild("BotHero2") == nil and workspace:FindFirstChild("BotHero1") == nil)
	check("в конце арена свободна", last("Lobby", C).status == "idle" and last("Lobby", C).arena == nil)
	check("после матча знамён у алтарей нет", workspace:FindFirstChild("MatchBanners") == nil)
	do -- награды матча: записаны и отправлены Вике после итога, вышедшей Ане карточка не ушла
		local P = __req("Profiles")
		local gotC, gotA = false, false
		for _, r in ipairs(P.rewardsSent or {}) do
			gotC = gotC or r[1] == C
			gotA = gotA or r[1] == A
		end
		check("Вика получила карточку наград матча", gotC)
		check("Ане, вышедшей до конца, карточка наград не ушла", not gotA)
		-- статистика игрока: сервер прислал цифры матча Вики (режим, сложность, время, уровень армии)
		local info
		for _, r in ipairs(P.matches or {}) do
			if r[1] == C and r.info then
				info = r.info
			end
		end
		check("цифры матча для статистики Вики", info ~= nil and info.mode == "bot" and info.difficulty == "hard"
			and (info.seconds or 0) > 0 and (info.armyLevel or 0) >= 1 and type(info.gold) == "number" and type(info.camps) == "number")
		print(string.format("-- лобби: статистика Вики: режим %s, бот %s, %d с, армия ур. %d, золото %d, лагерей %d, башен %d",
			tostring(info and info.mode), tostring(info and info.difficulty), info and info.seconds or 0, info and info.armyLevel or 0,
			info and info.gold or 0, info and info.camps or 0, info and info.towers or 0))
	end
	check("эффекты боя уходили клиентам", count("Fx", nil) > 0)
	-- движение бойцов: пачки по 10 байт на бойца, каждая влезает в ненадёжное событие (до ~900 байт)
	local moves, biggest, records = 0, 0, 0
	for _, f in ipairs(__FIRED) do
		if f.remote == "Move" then
			moves += 1
			biggest = math.max(biggest, buffer.len(f.data))
			records += buffer.len(f.data) // 10
		end
	end
	check("сервер слал пачки движения бойцов (" .. moves .. " пачек, " .. records .. " записей, самая большая " .. biggest .. " байт)",
		moves > 0 and biggest <= 800 and biggest % 10 == 0)
	-- Дым считаем по событиям за весь прогон: к концу матча повреждённые постройки могут быть уже разрушены.
	local crumbles = 0
	for _, f in ipairs(__FIRED) do
		if f.remote == "Fx" and type(f.data) == "table" then
			for _, ev in ipairs(f.data) do
				if type(ev) == "table" and ev.k == "crumble" then
					crumbles += 1
				end
			end
		end
	end
	check("повреждённые постройки дымились (" .. crumbles .. ")", crumbles > 0)

	-- Режимы с двумя героями на стороне. В превью переносов между серверами нет (как в Studio),
	-- поэтому матч идёт на арене этого сервера.
	local BotHeroM = require("BotHero")
	local D, E = newPlayer("Даша"), newPlayer("Егор")
	local function leave(p)
		local st = last("State", p)
		clock += 0.5
		Lobby:__fire(p, "leave", st and st.matchId)
	end
	at(30, function()
		check("2 против ботов: Даша и Егор в одном матче", last("Lobby", D).status == "playing" and last("Lobby", E).status == "playing")
		check("2 против ботов: оба на синей стороне, на разных местах", D:GetAttribute("MatchSide") == 1 and E:GetAttribute("MatchSide") == 1
			and D:GetAttribute("MatchSlot") == 1 and E:GetAttribute("MatchSlot") == 2)
		local sd = last("State", D)
		check("2 против ботов: Даша видит напарника", sd.allies ~= nil and sd.allies[1] == "Егор" and sd.vsBot == true)
		check("2 против ботов: у врага два бота (" .. BotHeroM.count(2) .. ")", BotHeroM.count(2) == 2 and BotHeroM.count(1) == 0)
		check("2 против ботов: сложность бота лёгкая", sd.botLevel == "Лёгкий")
	end)
	at(90, function()
		local b1, b2 = BotHeroM.brain(2, 1), BotHeroM.brain(2, 2)
		local t1, t2 = b1 and b1.task, b2 and b2.task
		check("2 против ботов: боты не бьют один кэмп", not (t1 and t2 and t1.kind == "farm" and t2.kind == "farm" and t1.camp == t2.camp))
		do
			-- золото кэмпа делится между игроком и ботом по урону (отчёт dot 173)
			local CreepsM = require("Creeps")
			local camp = CreepsM.campsOf(1)[1]
			local was, wasBot = camp.damageBy, camp.botDealt
			local x, y = {}, {} -- два бота
			camp.damageBy, camp.botDealt = { [E] = 20 }, { [x] = 10, [y] = 10 }
			local wasGold = camp.gold
			camp.gold = 14
			local s = CreepsM.goldSplit(camp)
			check(string.format("кэмп били игрок и два бота: 14 монет поделены без лишней (%d, %d, %d)", s.people, s.bots[x], s.bots[y]),
				s.people >= 7 and s.bots[x] >= 3 and s.bots[y] >= 3 and s.people + s.bots[x] + s.bots[y] == 14)
			camp.gold = wasGold
			camp.damageBy, camp.botDealt = { [E] = 30 }, {}
			check("игрок зачистил кэмп один: ботам ничего", next(CreepsM.goldSplit(camp).bots) == nil and CreepsM.goldSplit(camp).people == camp.gold)
			camp.damageBy, camp.botDealt = {}, { [x] = 5, [y] = 15 }
			local s2 = CreepsM.goldSplit(camp)
			check("два бота делят один кэмп, а не получают его дважды", s2.people == 0 and s2.bots[x] + s2.bots[y] == camp.gold)
			camp.damageBy, camp.botDealt = { [E] = 10 }, { [{ gone = true }] = 10 }
			check("доля ушедшего бота достаётся тем, кто остался", CreepsM.goldSplit(camp).people == camp.gold)
			camp.damageBy, camp.botDealt = was, wasBot
		end
		D:SetAttribute("HeroClass", "necro")
		D:SetAttribute("XP", (D:GetAttribute("XP") or 0) + 400)
		leave(D)
	end)
	at(92, function()
		check("напарник вышел: Егор доигрывает, рядом бот", last("Lobby", E).status == "playing" and BotHeroM.count(1) == 1)
		local heir = BotHeroM.brain(1, 1)
		check("бот доигрывает героем вышедшего: класс и уровень его (" .. heir.class .. ", " .. heir.level .. ")",
			heir.class == "necro" and heir.level > 1)
		check("напарнику сказали про бота", string.find(last("State", E).message or "", "Напарник вышел") ~= nil)
		leave(E)
	end)
	Lobby:__fire(D, "mode", "teambot", "easy")
	clock += 0.5
	Lobby:__fire(E, "mode", "teambot", "easy")
	check("2 против ботов: все вышли, арена свободна", last("Lobby", D).status == "idle" and last("Lobby", E).status == "idle")
	check("2 против ботов: героев бота не осталось", BotHeroM.count(1) == 0 and BotHeroM.count(2) == 0)

	local G, H, I, J = newPlayer("Гоша"), newPlayer("Галя"), newPlayer("Игорь"), newPlayer("Ира")
	at(30, function()
		check("2 на 2: Гоша и Галя за синих, Игорь и Ира за красных",
			G:GetAttribute("MatchSide") == 1 and H:GetAttribute("MatchSide") == 1 and I:GetAttribute("MatchSide") == 2 and J:GetAttribute("MatchSide") == 2)
		check("2 на 2: ботов нет", BotHeroM.count(1) == 0 and BotHeroM.count(2) == 0)
		check("2 на 2: против людей", last("State", G).vsBot == false and last("State", I).allies[1] == "Ира")
		local st = last("State", G)
		check("2 на 2: состояние у всех четверых", st and last("State", H) and last("State", I) and last("State", J) ~= nil)
		require("Heroes").onDeposit(G, 1, 10)
		require("Heroes").onDeposit(H, 1, 30)
	end)
	at(31, function()
		local c = last("State", G).army.choice
		check("2 на 2: виден вклад обоих", c ~= nil and c.myGiven == 10 and c.mate.given == 30 and c.mate.vote == nil)
		ArmyChoice:__fire(G, 3, last("State", G).matchId, 2)
	end)
	at(32, function()
		local c = last("State", H).army.choice
		check("2 на 2: напарнику виден чужой голос", c ~= nil and c.mate.vote == 3 and c.myVote == nil)
		ArmyChoice:__fire(H, 2, last("State", H).matchId, 2)
	end)
	at(33, function()
		local s = last("State", G)
		check("2 на 2: сказано, почему взято решение напарника (" .. tostring(s.message) .. ")",
			s.army.level == 2 and s.army.pickLine == "2" and string.find(s.message, "решает больший вклад: Галя, 30 против 10", 1, true) ~= nil)
	end)
	at(34, function()
		leave(I)
		leave(J)
	end)
	at(36, function()
		check("2 на 2: красные вышли, за них два бота", BotHeroM.count(2) == 2)
		leave(G)
		leave(H)
	end)
	for _, p in ipairs({ G, H, I, J }) do
		clock += 0.5
		Lobby:__fire(p, "mode", "team")
		if p ~= J then
			check("2 на 2: " .. p.Name .. " ждёт четверых", last("Lobby", p).status == "queued")
		end
	end
	check("2 на 2: после матча все свободны", last("Lobby", G).status == "idle" and last("Lobby", J).status == "idle")

	-- Группа друзей: позвать, принять, «Готов», лидер начинает «2 против ботов»; друзья в 1 на 1 — друг против друга
	do
		local K, L = newPlayer("Катя"), newPlayer("Лёва")
		clock += 1
		Lobby:__fire(K, "invite", L)
		local inv = last("Lobby", L).invites
		check("группа: Лёве пришло приглашение от Кати", inv and inv[1] and inv[1].name == "Катя")
		clock += 1
		Lobby:__fire(L, "accept", K)
		local pk, pl = last("Lobby", K).party, last("Lobby", L).party
		check("группа: Катя лидер, Лёва в группе", pk and pk.isLeader and pl and not pl.isLeader and #pk.members == 2)
		local people = last("Lobby", K).people or {}
		local together = false
		for _, d in ipairs(people) do
			if d.player == L then
				together = d.together
			end
		end
		check("группа: в списке игроков Лёва отмечен как в группе", together)
		clock += 1
		Lobby:__fire(L, "mode", "duel")
		check("группа: напарник сам режим не начинает", last("Lobby", L).status == "idle")
		clock += 1
		Lobby:__fire(K, "partyMode", "teambot", "hard")
		clock += 1
		Lobby:__fire(K, "start", "hard")
		check("группа: без «Готов» напарника матч не начался", last("Lobby", K).status == "idle")
		at(30, function()
			check("группа: Катя и Лёва вместе против ботов", K:GetAttribute("MatchSide") == 1 and L:GetAttribute("MatchSide") == 1
				and BotHeroM.count(2) == 2)
			check("группа: сложность из выбора лидера", last("State", K).botLevel == "Сложный")
			leave(K)
			leave(L)
		end)
		clock += 1
		Lobby:__fire(L, "ready", true)
		check("группа: Лёва готов", last("Lobby", K).party.allReady == true)
		clock += 1
		Lobby:__fire(K, "partyMode", "teambot", "easy")
		check("группа: смена сложности сбрасывает «Готов»", last("Lobby", K).party.allReady == false)
		clock += 1
		Lobby:__fire(K, "partyMode", "teambot", "hard")
		clock += 1
		Lobby:__fire(L, "ready", true)
		clock += 1
		Lobby:__fire(K, "start", "hard")
		check("группа: после матча группа цела, «Готов» сброшен", last("Lobby", K).party ~= nil and last("Lobby", K).party.allReady == false)

		-- друзья в 1 на 1 играют друг против друга, не дожидаясь чужих
		at(30, function()
			check("группа: друзья в 1 на 1 по разные стороны", K:GetAttribute("MatchSide") ~= L:GetAttribute("MatchSide")
				and K:GetAttribute("MatchSide") ~= nil and L:GetAttribute("MatchSide") ~= nil)
			leave(K)
			leave(L)
		end)
		clock += 1
		Lobby:__fire(K, "partyMode", "duel")
		clock += 1
		Lobby:__fire(L, "ready", true)
		clock += 1
		Lobby:__fire(K, "start")
		clock += 1
		Lobby:__fire(L, "leaveParty")
		check("группа: Лёва вышел — группы нет", last("Lobby", K).party == nil and last("Lobby", L).party == nil)
	end

	for _, line in ipairs(checks) do
		print("-- лобби: " .. line)
	end
	print(string.format("-- лобби: проверок %d, сообщений клиентам %d, игровое время %.0f с", #checks, #__FIRED, clock - 1000))
	workspace = Instance.new("Workspace") -- рисовать нечего
	return
end

-- houses / housesin: дома двора из облака на заготовках (houses_standins.luau: габарит модели, коробка стен,
-- крыша и зелёная «нарисованная дверь» по замерам настоящих мешей, фасад в -Z, как после импорта). Строит замки обеих
-- сторон за расу RACE и печатает по каждому дому: размер комнаты, влезает ли она в стены, где дверь относительно
-- нарисованной. housesin — вид изнутри: оболочка и потолок спрятаны, как у игрока в комнате.
if SCENARIO == "houses" or SCENARIO == "housesin" then
	local store = Instance.new("Folder")
	store.Name = "HDModels"
	store.Parent = game:GetService("ServerStorage")
	for name, list in pairs(require("HouseStandins")) do
		local m = Instance.new("Model")
		m.Name = name
		for _, it in ipairs(list) do
			local p = Instance.new("Part")
			p.Name = it[1]
			p.Size = Vector3.new(it[2][1], it[2][2], it[2][3])
			p.CFrame = CFrame.new(300 + it[3][1], 60 + it[3][2], 300 + it[3][3])
			p.Color = Color3.fromRGB(it[4][1], it[4][2], it[4][3])
			p.Parent = m
		end
		m.Parent = store
	end
	applyRace()
	Visuals.buildWorld()
	for _, h in ipairs(workspace:GetDescendants()) do
		if h.Name == "House" and h:IsA("Model") then
			local hd = h:FindFirstChild("HD")
			-- дом переименовывает части оболочки в Shell, поэтому заготовки узнаём по цвету
			local function boxOf(name)
				local want = (name == "walls") and Color3.fromRGB(150, 140, 120) or Color3.fromRGB(40, 200, 40)
				for _, d in ipairs(hd:GetDescendants()) do
					if d:IsA("BasePart") and math.abs(d.Color.R - want.R) + math.abs(d.Color.G - want.G) + math.abs(d.Color.B - want.B) < 0.02 then
						return d
					end
				end
			end
			local frame = h:GetAttribute("InteriorFrame")
			if frame then
				local size = h:GetAttribute("InteriorSize")
				local walls, paint = boxOf("walls"), boxOf("paint")
				-- комната в системе стен заготовки: насколько она внутри (минус — вылезает наружу)
				local margin = math.huge
				for _, sx in ipairs({ -1, 1 }) do
					for _, sz in ipairs({ -1, 1 }) do
						for _, sy in ipairs({ 0, 1 }) do
							local c = walls.CFrame:PointToObjectSpace(frame:PointToWorldSpace(Vector3.new(sx * size.X / 2, sy * size.Y, sz * size.Z / 2)))
							margin = math.min(margin, walls.Size.X / 2 - math.abs(c.X), walls.Size.Z / 2 - math.abs(c.Z))
						end
					end
				end
				local door = h:FindFirstChild("Door")
				local c = door:GetAttribute("Center")
				local pd = frame:PointToObjectSpace(paint.Position)
				local dd = frame:PointToObjectSpace(c)
				-- вход должен смотреть во двор: от рамки комнаты к двери — в сторону Цитадели
				local anc = h.Parent
				while anc and not string.match(anc.Name, "^Castle%d") do
					anc = anc.Parent
				end
				local castleX = ((anc and anc.Name == "Castle1") and -1 or 1) * Config.Map.CastleX
				local toCenter = Vector3.new(castleX - frame.Position.X, 0, -frame.Position.Z).Unit
				local facing = (c - frame.Position) * Vector3.new(1, 0, 1)
				print(string.format("-- дом %s: комната %.1f x %.1f, высота %.1f; запас до стен %.2f; дверь x %.1f, нарисованная x %.1f; к центру двора %.2f; глубина рамы: дверь %.1f, фасад %.1f",
					hd.Parent.Parent and hd.Parent.Parent.Name or "?", size.X, size.Z, size.Y, margin, dd.X, pd.X,
					facing.Unit:Dot(toCenter), -dd.Z, -pd.Z))
			else
				local lo, hi = math.huge, -math.huge
				for _, d in ipairs(hd:GetDescendants()) do
					if d:IsA("BasePart") then
						lo = math.min(lo, d.Position.Y - d.Size.Y / 2)
						hi = math.max(hi, d.Position.Y + d.Size.Y / 2)
					end
				end
				print(string.format("-- здание без комнаты: высота %.1f", hi - lo))
			end
			if SCENARIO == "housesin" then
				for _, d in ipairs(h:GetDescendants()) do
					if d:IsA("BasePart") and (d:IsDescendantOf(hd) or d.Name == "Ceiling") then
						d.Transparency = 1
					end
				end
			end
		end
	end
end

-- barracks: казармы всех рас в замках 1 и 2 смотрят дверью на Цитадель, а не на заднюю стену. Шаблоны повторяют файл
-- Studio (assets/HDModels.rbxmx): стены, крыша и дверь отдельными деталями, дверь в -Z, Yaw = 180
if SCENARIO == "barracks" then
	local HDModels, Visuals = require("HDModels"), require("Visuals")
	local Map = Config.Map
	local store = Instance.new("Folder")
	store.Name = "HDModels"
	store.Parent = game:GetService("ServerStorage")
	local T = { -- размеры деталей и сдвиг двери от середины стен; Yaw меняем, чтобы поймать любой разворот
		Midnight = { walls = { 19.3, 13.6, 15.4 }, door = { 12.6, 9.6, 2.6 }, z = -5, arch = "-7.6,7.6,12.5,0.5", rect = "0.0816,0.9217,0.2088,0.7407" },
		Temple = { walls = { 25.7, 11.8, 18.9 }, door = { 8.7, 8.8, 7.4 }, z = -8.6, arch = "-3.6,3.6,8.6,0.5", rect = "0.1684,0.8346,0.2351,0.7384" },
		Pirates = { walls = { 29.3, 18.6, 23.8 }, door = { 12.2, 8.9, 1.2 }, z = -8, arch = "-4.4,4.4,7.8,0.5", rect = "0.1596,0.8396,0.2571,0.7435" },
	}
	local doors = 0
	for race, t in pairs(T) do
		local room = Instance.new("Model")
		room.Name = race .. "_Barracks_Interior"
		Instance.new("Part").Parent = room
		room.Parent = store
		for _, yaw in ipairs({ 180, 0 }) do
			local m = Instance.new("Model")
			m.Name = race .. "_Barracks"
			local function part(name, size, y, z)
				local p = Instance.new("Part")
				p.Name = name
				p.Size = Vector3.new(size[1], size[2], size[3])
				p.CFrame = CFrame.new(500, 40 + y, 500 + z)
				p.Parent = m
			end
			part("walls_geom", t.walls, t.walls[2] / 2, 0)
			part("roof_geom", { t.walls[1], 6, t.walls[3] }, t.walls[2] + 3, 0)
			part("door_geom", t.door, t.door[2] / 2, t.z)
			m:SetAttribute("Yaw", yaw)
			m:SetAttribute("Fit", 1.25)
			m:SetAttribute("DoorArch", t.arch)
			m:SetAttribute("RoomRect", t.rect)
			m.Parent = store
			for side = 1, 2 do
				local x = (side == 1 and -1 or 1) * Map.BarracksX
				local _, model = Visuals.buildBuilding({ btype = "Barracks", side = side, race = race, x = x, z = 0,
					size = Config.Buildings.Barracks.size }, workspace)
				local where = race .. ", замок " .. side .. ", Yaw " .. yaw
				local frame = assert(model:GetAttribute("InteriorFrame"), "нет комнаты: " .. where)
				local toCitadel = side == 1 and 1 or -1
				assert(frame.LookVector.X * toCitadel > 0.9, "казарма дверью не к Цитадели: " .. where)
				for _, d in ipairs(model:GetDescendants()) do
					local at = d:GetAttribute("Center")
					if at then
						assert((at.X - x) * toCitadel > 0, "створки с другой стороны: " .. where)
						doors += 1
					end
				end
				model:Destroy()
			end
			m:Destroy()
		end
	end
	assert(doors == 12, "створок проверено " .. doors .. ", должно быть 12")
	print("-- казармы: двери всех рас смотрят на Цитадель")
end

-- Заготовки моделей обликов вместо тех, что сервер грузит из облака (LookStock)
local function lookModels()
	local RS = game:GetService("ReplicatedStorage")
	local folder = Instance.new("Folder")
	folder.Name = "LookModels"
	local function add(name, size)
		local m = Instance.new("Model")
		m.Name = name
		local p = Instance.new("Part")
		p.Name = "HDPart"
		p.Size = Vector3.new(size[1], size[2], size[3])
		p.CFrame = CFrame.new(0, size[2] / 2, 0)
		p.Anchored, p.CanCollide, p.CanQuery = true, false, false
		p.Parent = m
		m.WorldPivot = CFrame.new()
		m:SetAttribute("Pieces", 1)
		m.Parent = folder
	end
	for name, size in pairs(require("LookRooms").Size) do
		add(name, size)
	end
	for id, extra in pairs(require("BuildingLooks").Extra) do
		if extra.size then
			add("Look_House_" .. string.gsub(id, "^facade_", ""), extra.size)
		end
		for name, size in pairs(extra.parts or {}) do
			add(name, size)
		end
	end
	folder.Parent = RS
end

-- castledecor: замок расы RACE (по умолчанию Королевство) с домами и декором из Tripo. Вместо моделей коробки их
-- настоящих размеров. Проверяет, что двор и комнаты обставлены новыми моделями, вещи не вылезают из комнат,
-- не стоят друг в друге, у дверей и посередине прохода свободно, а во дворе ничего не ушло в стену.
if SCENARIO == "castledecor" then
	local HDModels = require("HDModels")
	local race, show = string.match(RACE or "Kingdom", "^(%w+)(.*)$")
	-- дома: ширина, высота, глубина моделей (перед в +Z: в HDAssets у них yaw 180)
	local SHELLS = {
		Kingdom = { Tavern = { 20.68, 27, 18.8 }, Chapel = { 15.42, 33.64, 21.16 }, Stable = { 21.4, 14.94, 18.48 },
			SiegeWorkshop = { 22.06, 19.39, 20.1 }, Garrison = { 28.8, 23, 22 } },
		Midnight = { Lab = { 18.5, 27.72, 16.62 }, GeneratorTower = { 18, 29.72, 12.43 }, WolfDen = { 20.14, 25.24, 17.24 },
			Crypt = { 11.5, 16.01, 12.75 }, Garrison = { 30.36, 30.06, 23.15 } },
		Temple = { TeaHouse = { 22.94, 27.7, 21.84 }, RobotWorkshop = { 24.22, 20.3, 20.64 }, StupaBell = { 17.7, 29.4, 19.35 },
			Pagoda = { 14.94, 29, 14.94 }, Garrison = { 33.28, 31, 30.22 } },
		Pirates = { Shipyard = { 19.55, 20.75, 23.88 }, Tavern = { 22.34, 34.1, 21.37 }, Treasury = { 21.4, 27.5, 17.82 },
			Lighthouse = { 19.65, 33.8, 15.52 }, Garrison = { 34.23, 33.3, 26.14 } },
	}
	local store = Instance.new("Folder")
	store.Name = "HDModels"
	store.Parent = game:GetService("ServerStorage")
	local assets = require("HDAssets")
	local function standin(name, size)
		local entry = assets[name]
		assert(entry, "нет в HDAssets: " .. name)
		local m = Instance.new("Model")
		m.Name = name
		local p = Instance.new("Part")
		p.Name = "HDPart"
		p.Size = Vector3.new(size[1], size[2], size[3])
		p.CFrame = CFrame.new(500, 40, 500)
		p.Parent = m
		for key, v in pairs(entry.attrs or {}) do
			m:SetAttribute(key, v)
		end
		if entry.yaw then
			m:SetAttribute("Yaw", entry.yaw)
		end
		m.Parent = store
	end
	for what, size in pairs(assert(SHELLS[race], "нет размеров домов: " .. race)) do
		standin(race .. "_" .. what, size)
	end
	for name, size in pairs(HDModels.Decor) do
		standin(name, size)
	end
	-- Цитадель: у Королевства из облака (комната 23,8 на 19,5), у других рас шаблон из файла Studio, атрибуты оттуда
	local keep = ({ Midnight = { size = { 28, 32.8, 27.7 }, attrs = { DoorArch = "-4.4,4.4,13.5,0.5", RoofAt = 1, RoomRect = "0.2104,0.7875,0.2380,0.7942", Yaw = 0 } },
		Temple = { size = { 28, 35.6, 28 }, attrs = { DoorArch = "-5.3,5.3,15,0.5", RoofAt = 0.923, RoomRect = "0.1671,0.8304,0.1803,0.8325", Yaw = 0 } },
		Pirates = { size = { 28, 39.5, 27.2 }, attrs = { DoorArch = "-4.3,4.3,13.5,0", RoofAt = 0.86, RoomRect = "0.129,0.871,0.1625,0.8375", Yaw = 0 } } })[race]
	if keep then
		assets[race .. "_Citadel"] = keep
	end
	standin(race .. "_Citadel", keep and keep.size or { 33.06, require("Castle").RoofY - 2, 27.1 })
	local holder = Instance.new("Folder")
	holder.Name = "CastleDecor"
	holder.Parent = workspace
	local Map = Config.Map
	local origin = CFrame.new(0, Map.BaseHeight, 0)
	Visuals.buildHomeCastle(race, origin, holder)

	local function boxOf(m, frame)
		local lo, hi = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
		local p = m:FindFirstChild("HDPart", true)
		local h = p.Size / 2
		for _, x in ipairs({ -1, 1 }) do
			for _, y in ipairs({ -1, 1 }) do
				for _, z in ipairs({ -1, 1 }) do
					local q = frame:PointToObjectSpace(p.CFrame:PointToWorldSpace(Vector3.new(h.X * x, h.Y * y, h.Z * z)))
					lo, hi = lo:Min(q), hi:Max(q)
				end
			end
		end
		return lo, hi
	end
	local function decorOf(root)
		local out = {}
		for _, d in ipairs(root:GetDescendants()) do
			if d:IsA("Model") and HDModels.Decor[d.Name] then
				table.insert(out, d)
			end
		end
		return out
	end
	-- насколько две коробки (на полу) заходят друг в друга
	local function deep(a, b)
		return math.min(math.min(a[2].X, b[2].X) - math.max(a[1].X, b[1].X), math.min(a[2].Z, b[2].Z) - math.max(a[1].Z, b[1].Z))
	end

	-- Дорога героя к двери: где вертикаль над точкой (x, z) входит в твёрдую деталь и выходит из неё, в осях frame.
	-- Герой с короткими ногами (HipHeight 0,86) застревает на ступеньке, поэтому подъём должен быть пологим
	local function column(p, frame, x, z)
		local a, b = p.CFrame:PointToObjectSpace(frame:PointToWorldSpace(Vector3.new(x, 0, z))), p.CFrame:PointToObjectSpace(frame:PointToWorldSpace(Vector3.new(x, 1, z)))
		local d, h, t0, t1 = b - a, p.Size / 2, -math.huge, math.huge
		for _, i in ipairs({ "X", "Y", "Z" }) do
			if math.abs(d[i]) < 1e-6 then
				if math.abs(a[i]) > h[i] then
					return nil
				end
			else
				local u, v = (-h[i] - a[i]) / d[i], (h[i] - a[i]) / d[i]
				t0, t1 = math.max(t0, math.min(u, v)), math.min(t1, math.max(u, v))
			end
		end
		if t0 < t1 then
			return t0, t1
		end
		return nil
	end
	local solidParts = {}
	for _, d in ipairs(holder:GetDescendants()) do
		if d:IsA("BasePart") and d.CanCollide then
			table.insert(solidParts, d)
		end
	end
	-- путь от z0 до z1 (в осях frame) на трёх линиях по ширине; возвращает самый крутой подъём и что на нём стоит
	local function climb(frame, x, z0, z1, start, noDecor)
		local worst, what = 0, "ничего"
		for _, dx in ipairs({ -1, 0, 1 }) do
			local y = start
			for z = z0, z1, 0.1 do
				local top, who = start, nil
				for _, p in ipairs(solidParts) do
					if not (p.Parent and p.Parent.Name:match("^Leaf")) and not (noDecor and p.Name == "Body") then
						local lo, hi = column(p, frame, x + dx, z)
						if lo and lo < y + 4.5 and hi > top then -- выше головы не мешает
							top, who = hi, p
						end
					end
				end
				if top - y > worst then
					worst, what = top - y, string.format("%s < %s, z %.1f", who.Name, who.Parent.Name, z)
				end
				y = top
			end
		end
		return worst, what
	end

	-- Куда герой может дойти внутри комнаты: заливка от двери кругом радиуса r (в осях frame, шаг 0,25). Место, где
	-- стоять можно, но куда не пройти, видно игроку и раздражает (задняя часть лаборатории за столом с колбами)
	local function walk(interior, frame, size, door, r)
		local boxes, step = {}, 0.25
		for _, p in ipairs(solidParts) do
			if p:IsDescendantOf(interior) and p.Name ~= "Floor" and p.Name ~= "DoorRamp" then
				local lo, hi = Vector3.one * math.huge, Vector3.one * -math.huge
				for i = 0, 7 do
					local c = frame:PointToObjectSpace(p.CFrame:PointToWorldSpace(p.Size / 2 * Vector3.new(i % 2 * 2 - 1, (i // 2) % 2 * 2 - 1, i // 4 * 2 - 1)))
					lo, hi = lo:Min(c), hi:Max(c)
				end
				if lo.Y < 5 and hi.Y > 1 and hi.X > -size.X / 2 - 1 and lo.X < size.X / 2 + 1 and hi.Z > -size.Z / 2 - 1 and lo.Z < size.Z / 2 + 1 then
					table.insert(boxes, { lo, hi })
				end
			end
		end
		local nx, nz = math.floor(size.X / 2 / step), math.floor(size.Z / 2 / step)
		local function free(i, j)
			local x, z = i * step, j * step
			if math.abs(x) > size.X / 2 - 0.5 - r or z > size.Z / 2 - 0.5 - r then
				return false
			end
			for _, b in ipairs(boxes) do
				local dx, dz = math.max(b[1].X - x, x - b[2].X, 0), math.max(b[1].Z - z, z - b[2].Z, 0)
				if dx * dx + dz * dz < r * r then
					return false
				end
			end
			return true
		end
		local mark = {}
		for i = -nx, nx do
			mark[i] = {}
			for j = -nz, nz do
				mark[i][j] = free(i, j) and 1 or 0
			end
		end
		local queue = {}
		local function visit(i, j)
			if mark[i] and mark[i][j] == 1 then
				mark[i][j] = 2
				table.insert(queue, { i, j })
			end
		end
		for j = -nz, -nz + 12 do
			visit(math.round(door.X / step), j)
		end
		local n = 0
		while n < #queue do
			n += 1
			local q = queue[n]
			visit(q[1] + 1, q[2]); visit(q[1] - 1, q[2]); visit(q[1], q[2] + 1); visit(q[1], q[2] - 1)
		end
		local lost, where = 0, ""
		for i = -nx, nx do
			for j = -nz, nz do
				if mark[i][j] == 1 then
					lost += step * step
					where = string.format("x %.1f z %.1f", i * step, j * step)
				end
			end
		end
		return n * step * step, lost, where
	end

	local rooms, inRooms = 0, {}
	for _, m in ipairs(holder:GetDescendants()) do
		local frame = m:IsA("Model") and m:GetAttribute("InteriorFrame")
		if frame then
			rooms += 1
			local size = m:GetAttribute("InteriorSize")
			local list = decorOf(m:FindFirstChild("Interior"))
			assert(#list >= 5, "комната без новой мебели: " .. #list)
			local boxes = {}
			for _, d in ipairs(list) do
				inRooms[d] = true
				local lo, hi = boxOf(d, frame)
				assert(lo.X > -size.X / 2 + 0.2 and hi.X < size.X / 2 - 0.2 and hi.Z < size.Z / 2 - 0.2 and lo.Y > 0.25 and hi.Y < size.Y,
					string.format("%s вылезает из комнаты: x %.1f..%.1f, z до %.1f, верх %.1f (комната %.1f x %.1f x %.1f)", d.Name, lo.X, hi.X, hi.Z, hi.Y, size.X, size.Y, size.Z))
				assert(lo.X > 1.1 or hi.X < -1.1 or lo.Z > -size.Z / 2 + 3.5, d.Name .. " загораживает дверь")
				for _, o in ipairs(boxes) do
					-- табурет стоит краем под круглой столешницей, поэтому для него считаем расстояние между серединами
					local small = d.Name:match("Stool") or o[3]:match("Stool")
					local apart = ((lo + hi) / 2 - (o[1] + o[2]) / 2) * Vector3.new(1, 0, 1)
					assert(deep({ lo, hi }, o) < 0.45 or small and apart.Magnitude > 2.2, string.format("%s стоит в %s", d.Name, o[3]))
				end
				table.insert(boxes, { lo, hi, d.Name })
			end
			local door = m:FindFirstChild("Door")
			local at = frame:PointToObjectSpace(door:GetAttribute("Center"))
			-- створки (открывает Interiors.client.lua, 90° вокруг Hinge) не задевают ни стен, ни мебели ни в одном положении
			for _, leaf in ipairs(door:GetChildren()) do
				local hinge, dir = leaf:GetAttribute("Hinge"), leaf:GetAttribute("Dir")
				for _, p in ipairs(leaf:GetChildren()) do
					local rel, h = hinge:ToObjectSpace(p.CFrame), p.Size / 2
					for angle = 0, 90, 15 do
						local cf = hinge * CFrame.Angles(0, math.rad(angle) * dir, 0) * rel
						for i = 0, 7 do
							local corner = cf:PointToWorldSpace(h * Vector3.new(i % 2 * 2 - 1, (i // 2) % 2 * 2 - 1, i // 4 * 2 - 1))
							local q = frame:PointToObjectSpace(corner)
							for _, b in ipairs(boxes) do
								local gap = math.max(b[1].X - q.X, q.X - b[2].X, b[1].Y - q.Y, q.Y - b[2].Y, b[1].Z - q.Z, q.Z - b[2].Z)
								assert(gap > -0.15, string.format("дверь на %d градусах входит в %s", angle, b[3]))
							end
							if q.Y < 4 then -- выше начинается арка, там створка прячется в толще стены
								for _, w in ipairs(solidParts) do
									if w.Name == "Wall" or w.Name == "DoorFrame" or w.Name == "DoorLining" then
										local s, u = w.Size / 2, w.CFrame:PointToObjectSpace(corner)
										assert(math.min(s.X - math.abs(u.X), s.Y - math.abs(u.Y), s.Z - math.abs(u.Z)) < 0.12,
											string.format("дверь на %d градусах входит в стену (%s)", angle, w.Name))
									end
								end
							end
						end
					end
				end
			end
			if size.X > 23 and size.Z < 18 then -- казарма: дверь к Цитадели, а не к задней стене
				assert(origin:PointToObjectSpace(door:GetAttribute("Center")).Z < Map.BarracksX - Map.CitadelX - 5, "дверь казармы смотрит на стену замка")
			end
			-- удар и заряд посоха сквозь дверь: сервер не знает, что створка у игрока открыта, поэтому на луче в проёме
			-- не должно быть ничего твёрдого (отчёт dot 403)
			for _, dx in ipairs({ -1, 0, 1 }) do
				local from = frame:PointToWorldSpace(Vector3.new(at.X + dx, 4, at.Z - 3))
				local to = frame:PointToWorldSpace(Vector3.new(at.X + dx, 4, at.Z + 2))
				for _, p in ipairs(solidParts) do
					local u, v, h = p.CFrame:PointToObjectSpace(from), p.CFrame:PointToObjectSpace(to), p.Size / 2
					local t0, t1 = 0, 1
					for _, i in ipairs({ "X", "Y", "Z" }) do
						local d = v[i] - u[i]
						if math.abs(d) < 1e-6 then
							t1 = math.abs(u[i]) > h[i] and -1 or t1
						else
							t0 = math.max(t0, math.min((-h[i] - u[i]) / d, (h[i] - u[i]) / d))
							t1 = math.min(t1, math.max((-h[i] - u[i]) / d, (h[i] - u[i]) / d))
						end
					end
					assert(t0 >= t1, string.format("луч в проёме двери упирается в %s < %s", p.Name, p.Parent.Name))
				end
			end
			local rise, what = climb(frame, at.X, at.Z - 9, -size.Z / 2 + 2.5, math.min(0, Map.BaseHeight - frame.Position.Y))
			assert(rise < 0.08, string.format("у двери ступенька %.2f (%s): герой с короткими ногами застрянет", rise, what))
			local area, lost, where = walk(m:FindFirstChild("Interior"), frame, size, at, 1.3)
			print(string.format("-- герой шириной 2,6 ходит по %.0f кв. стадов, отрезано %.1f", area, lost))
			assert(area > 8 and lost < 1.5, string.format("герой не дойдёт до части комнаты: %.1f кв. стадов у %s", lost, where))
			print(string.format("-- комната %.1f x %.1f, высота %.1f, вещей %d, дверь x %.1f z %.1f", size.X, size.Z, size.Y, #list, at.X, at.Z))
		end
	end
	do -- главная башня: герой упирается в наружную стену, а не проходит в кладку до комнаты (Studio, e2158660)
		local keep = holder:FindFirstChild("Citadel")
		local frame, size = keep:GetAttribute("InteriorFrame"), keep:GetAttribute("InteriorSize")
		local at = frame:PointToObjectSpace(keep:FindFirstChild("Door"):GetAttribute("Center"))
		local parts = {}
		for _, p in ipairs(keep:GetDescendants()) do
			if p:IsA("BasePart") and p.CanCollide then
				table.insert(parts, p)
			end
		end
		local function full(x, y, z) -- твёрдая ли точка; оси башни, перед в -Z
			local q = origin:PointToWorldSpace(Vector3.new(x, y, z))
			for _, p in ipairs(parts) do
				local v, h = p.CFrame:PointToObjectSpace(q), p.Size / 2
				if math.abs(v.X) <= h.X and math.abs(v.Y) <= h.Y and math.abs(v.Z) <= h.Z
					and (p.Shape ~= Enum.PartType.Cylinder or v.Y ^ 2 + v.Z ^ 2 <= h.Y ^ 2) then
					return p
				end
			end
			return nil
		end
		-- на сколько стадов от середины стоит стена: сбоку, сзади, спереди мимо ворот; у подножия и выше
		local WALL = { Kingdom = { 14.3, 11.6, 11.6 }, Midnight = { 11.7, 11.7, 11.7 }, Temple = { 12.8, 12.7, 12.6 }, Pirates = { 13.3, 13.2, 13.2 } }
		local want = WALL[race]
		for _, y in ipairs({ 3.5, 6, 9, 13, 24 }) do
			for u = -7.5, 7.5, 0.5 do
				for _, c in ipairs({ { -want[1] + 0.2, u }, { want[1] - 0.2, u }, { u, want[2] - 0.2 }, { u, -want[3] + 0.2, true } }) do
					if not c[3] or math.abs(u) > 6 then
						assert(full(c[1], y, c[2]), string.format("%s: в стене башни пусто: вбок %.1f, вверх %.1f, назад %.1f", race, c[1], y, c[2]))
					end
				end
			end
		end
		for _, p in ipairs(parts) do
			if p.Name == "Form" then
				assert(p:GetAttribute("HouseShell") and p.Transparency == 1, "стена башни видна или останется при другом фасаде")
				for _, i in ipairs({ -0.5, 0, 0.5 }) do
					for _, j in ipairs({ -0.5, 0, 0.5 }) do
						for _, h in ipairs({ -0.5, 0, 0.5 }) do
							local corner = p.CFrame:PointToWorldSpace(p.Size * Vector3.new(i, j, h) * (p.Shape == Enum.PartType.Cylinder and Vector3.new(1, 0.7, 0.7) or Vector3.one))
							local q, l = frame:PointToObjectSpace(corner), origin:PointToObjectSpace(corner)
							assert(math.abs(q.X) > size.X / 2 - 0.1 or math.abs(q.Z) > size.Z / 2 - 0.1 or q.Y > size.Y, race .. ": стена башни стоит в комнате")
							assert(not (math.abs(l.X) < 0.9 and l.Z > 14.5), race .. ": стена башни мешает лестнице на крышу")
						end
					end
				end
			end
		end
		-- проход к двери: ни одна наружная стена не заходит в него
		for _, dx in ipairs({ -3.4, 0, 3.4 }) do
			for z = -16, at.Z, 0.5 do
				for _, y in ipairs({ 2.5, 5, 8 }) do
					local q = origin:PointToObjectSpace(frame:PointToWorldSpace(Vector3.new(at.X + dx, y, z)))
					local p = full(q.X, q.Y, q.Z)
					assert(not p or p.Name ~= "Form", string.format("%s: стена башни в проходе к двери: %.1f %.1f", race, q.X, q.Z))
				end
			end
		end
		print("-- главная башня: наружные стены на месте")
	end
	for _, p in ipairs(solidParts) do -- въезды, в том числе без комнаты (колокольня Лотоса): от земли до верха без ступенек
		if p.Name == "DoorRamp" then
			local right, up = p.CFrame.RightVector, p.Size.Z / 2
			local frame = CFrame.new(p.Position) * CFrame.Angles(0, math.atan2(-right.Z, right.X), 0)
			local inside = p.Parent.Name == "Furniture" -- помост в комнате: трон на нём не ступенька
			local rise, what = climb(frame, 0, -up - 1, up + 0.4,
				inside and -p.Size.Z * 0.5 * math.abs(p.CFrame.LookVector.Y) + 0.1 or Map.BaseHeight - p.Position.Y, inside)
			assert(rise < 0.08, string.format("на въезде %s ступенька %.2f (%s)", p.Parent.Name, rise, what))
		end
	end
	local expect = ({ Kingdom = 4, Midnight = 3, Temple = 3, Pirates = 4 })[race] -- дома с комнатой, казарма и Цитадель
	assert(rooms == expect, string.format("комнат должно быть %d, а их %d", expect, rooms))

	local yard, seen = {}, {}
	local a = Map.CastleApothem - 2.5 -- внутренняя грань стены
	for _, d in ipairs(decorOf(holder)) do
		if not inRooms[d] then
			local lo, hi = boxOf(d, origin)
			local p = d:FindFirstChild("HDPart", true)
			local kind = d.Name:gsub("Red$", "")
			seen[kind] = (seen[kind] or 0) + 1
			-- сундуки у ворот Братства стоят снаружи стен, их место проверяет сцена с воротами
			if kind:match("_Brazier$") then -- у ворот снаружи и на крышах: места проверяет сцена с воротами, здесь только огонь
				local n = 0
				for _, e in ipairs(d.Parent:GetDescendants()) do
					if e.Name == "Flame" and e:IsA("ParticleEmitter") and (e.Parent.Position - boxOf(d, CFrame.new())).Magnitude < 7 then
						n += 1
					end
				end
				assert(n == 1, string.format("в жаровне (x %.0f, z %.0f) огней %d", p.Position.X, p.Position.Z, n))
			elseif kind ~= "Prop_WeaponRack" and not (race == "Pirates" and kind == "Prop_Chest") then
				for _, x in ipairs({ lo.X, hi.X }) do
					for _, z in ipairs({ lo.Z, hi.Z }) do
						local out = math.max(math.abs(z), math.abs(x) * 0.8660254 + math.abs(z) * 0.5) - a
						assert(out < 1.6, string.format("%s ушёл в стену на %.1f (x %.0f, z %.0f)", d.Name, out, p.Position.X, p.Position.Z))
					end
				end
				for _, o in ipairs(yard) do
					assert(deep({ lo, hi }, o) < 0.6 or kind == o[3] and kind:match("Dummy"), string.format("%s стоит в %s (x %.0f, z %.0f)", d.Name, o[3], p.Position.X, p.Position.Z))
				end
				-- дома на площадках и казарма
				for i, q in ipairs(Map.BuildPlots) do
					local plot = { Vector3.new(q[1] - 11, 0, q[2] - 10), Vector3.new(q[1] + 11, 0, q[2] + 10) }
					assert(kind:match("Catapult") or kind:match("Gargoyle") or kind == "Temple_Forge" or kind == "Pirates_Figurehead" or deep({ lo, hi }, plot) < 1, string.format("%s стоит на площадке %d", d.Name, i))
				end
				table.insert(yard, { lo, hi, kind })
			end
		end
	end
	local names = {}
	for kind, n in pairs(seen) do
		table.insert(names, kind .. " " .. n)
	end
	table.sort(names)
	print("-- во дворе: " .. table.concat(names, ", "))
	local own = ({ Kingdom = "Catapult", Midnight = "Gargoyle", Temple = "Forge", Pirates = "Figurehead" })[race] -- что ставится прямо на площадках домов
	for _, what in ipairs({ "Tent", "Campfire", "Forge", "Dummy", "Target", "Supplies", "YardLamp", "Brazier", own }) do
		assert(seen[race .. "_" .. what], "во дворе не нашлось: " .. what)
	end
	assert(seen.Kingdom_Anvil, "у горна нет наковальни")
	-- дома, казарма и палатки твёрдые до самой крыши (Visuals/Solids): раньше сквозь крышу проваливались
	local forms = 0
	for _, m in ipairs(holder:GetDescendants()) do
		if m:IsA("Model") and m.Name == "House" then
			local n, top, roof = 0, -math.huge, -math.huge
			for _, p in ipairs(m:GetDescendants()) do
				if p:IsA("BasePart") and p.Name == "Form" then
					assert(p.CanCollide and p.Transparency == 1, "форма дома видна или не твёрдая")
					n += 1
					top = math.max(top, p.Position.Y + p.Size.Y / 2)
				elseif p.Name == "Shell" then
					roof = math.max(roof, p.Position.Y + p.Size.Y / 2)
				end
			end
			assert(n > 15 and top > roof - 6, string.format("крыша дома не твёрдая: деталей %d, верх %.1f при крыше %.1f", n, top, roof))
			forms += 1
		end
	end
	assert(forms >= 4, "твёрдых домов на базе только " .. forms)
	-- редактор обликов: у каждого здания списка метка и камера, стол в зале, украшения ставятся и убираются без следа
	do
		local Looks, LookDraw = require("BuildingLooks"), require("LookDraw")
		lookModels()
		local houses = {}
		for _, m in ipairs(game:GetService("CollectionService"):GetTagged("LookHouse")) do
			houses[m:GetAttribute("Look")] = m
		end
		-- вышел в лобби посреди прогрева: копий перед камерой нет, а при новом входе облик готовится снова (отчёт dot 452)
		do
			local Players, id = game:GetService("Players"), race .. "_Barracks"
			local had, wait, spawn, threads = Players.LocalPlayer, task.wait, task.spawn, {}
			local me = had or Instance.new("Model")
			Players.LocalPlayer = me
			local was = me:GetAttribute("InHomeBase")
			task.wait = coroutine.yield
			task.spawn = function(f, ...)
				local co = coroutine.create(f)
				table.insert(threads, co)
				assert(coroutine.resume(co, ...))
			end
			local function run(times)
				for _ = 1, times do
					for i = #threads, 1, -1 do
						if coroutine.status(threads[i]) ~= "dead" then
							assert(coroutine.resume(threads[i]))
						end
					end
				end
			end
			me:SetAttribute("InHomeBase", true)
			LookDraw.set(houses[id], "facade", id)
			run(3)
			assert(workspace:FindFirstChild("LookWarm"), "прогрев не начался")
			LookDraw.set(houses[id], "facade", nil)
			me:SetAttribute("InHomeBase", nil)
			run(2)
			assert(not workspace:FindFirstChild("LookWarm"), "прогрев не прервался после выхода из замка")
			me:SetAttribute("InHomeBase", true)
			LookDraw.set(houses[id], "facade", id)
			run(3)
			assert(workspace:FindFirstChild("LookWarm") and not LookDraw.now(houses[id], "facade"), "при новом входе облик не прогревается")
			run(120)
			assert(not workspace:FindFirstChild("LookWarm") and LookDraw.now(houses[id], "facade") == id, "после нового входа облик не встал")
			LookDraw.set(houses[id], "facade", nil)
			me:SetAttribute("InHomeBase", was)
			Players.LocalPlayer, task.wait, task.spawn = had, wait, spawn
			print("-- прогрев прерывается при выходе из замка: " .. id)
		end
		for _, b in ipairs(Looks.Buildings[race]) do
			local m = houses[race .. "_" .. b.id]
			assert(m and m:GetAttribute("LookFrame") and m:GetAttribute("LookSize"), "редактор не найдёт здание " .. b.id)
			assert((m:GetAttribute("InteriorFrame") ~= nil) == (b.room == true), "комната здания не как в списке обликов: " .. b.id)
			local frame = m:GetAttribute("LookFrame")
			do
				local size, inner = m:GetAttribute("LookSize"), m:GetAttribute("InteriorFrame")
				local room = inner and frame:PointToObjectSpace(inner.Position)
				print(string.format("-- габарит %s: %.1f x %.1f x %.1f%s", b.id, size.X, size.Y, size.Z, room and string.format(
					", комната %.1f x %.1f x %.1f, середина вбок %.1f, наружу %.1f, пол %.1f", m:GetAttribute("InteriorSize").X, m:GetAttribute("InteriorSize").Y,
					m:GetAttribute("InteriorSize").Z, room.X, room.Z, room.Y) or ""))
			end
			assert(math.abs(frame.Position.Y - Map.BaseHeight) < 3, "подошва здания не у земли: " .. b.id)
			for _, part in ipairs(Looks.PARTS) do
				if Looks.Extra[Looks.id(part, race, b.id)] then
					local before, colors = #m:GetDescendants(), {}
					for _, p in ipairs(m:GetDescendants()) do
						if p:IsA("BasePart") then
							colors[p] = { p.Color, p.Material, p.Transparency, p.CanCollide }
						end
					end
					LookDraw.set(m, part, race .. "_" .. b.id)
					local made = #m:GetDescendants() - before
					assert(made > 3 and made < 450, string.format("%s %s: деталей %d", part, b.id, made))
					for _, p in ipairs(m:FindFirstChild("Look_" .. part):GetDescendants()) do
						if p:IsA("BasePart") then
							assert(not p.CanCollide or p.Name == "LookBody" or p.Name == "LookLadder", "украшение мешает ходить")
							if part == "interior" then
								local q, size = m:GetAttribute("InteriorFrame"):PointToObjectSpace(p.Position), m:GetAttribute("InteriorSize")
								local want = require("LookRooms").List[race .. "_" .. b.id].size
								assert(math.abs(size.X - want[1]) < 0.3 and math.abs(size.Y - want[2]) < 0.7 and math.abs(size.Z - want[3]) < 0.3,
									string.format("%s: комната %.1f %.1f %.1f, а расставлено на %.1f %.1f %.1f", b.id, size.X, size.Y, size.Z, want[1], want[2], want[3]))
								assert(math.abs(q.X) < size.X / 2 and math.abs(q.Z) < size.Z / 2 and q.Y > 0 and q.Y < size.Y, "отделка вышла за комнату")
							end
						end
					end
					for _, p in ipairs(part == "interior" and m.Interior:GetDescendants() or {}) do
						if p:IsA("BasePart") and p.Parent:GetAttribute("Furn") then
							assert(p.Transparency == 1 and not p.CanCollide, "прежняя мебель осталась: " .. p.Parent.Name)
						end
					end
					if part == "facade" then -- другой дом не стоит в декоре двора
						local lo, hi = Vector3.new(math.huge, 0, math.huge), Vector3.new(-math.huge, 0, -math.huge)
						local shape = m.Look_facade:FindFirstChildWhichIsA("Model"):FindFirstChild("HDPart", true)
						for _, x in ipairs({ -0.5, 0.5 }) do
							for _, z in ipairs({ -0.5, 0.5 }) do
								local q = shape.CFrame:PointToWorldSpace(shape.Size * Vector3.new(x, 0, z))
								lo, hi = lo:Min(q), hi:Max(q)
							end
						end
						for _, d in ipairs(decorOf(holder)) do
							local q = d:GetPivot().Position
							if not d:IsDescendantOf(m) and q.X > lo.X and q.X < hi.X and q.Z > lo.Z and q.Z < hi.Z then
								local at = frame:PointToObjectSpace(q)
								print(string.format("-- в габарите дома стоит %s: вбок %.1f, наружу %.1f, вверх %.1f", d.Name, at.X, at.Z, at.Y))
							end
						end
					end
					print(string.format("-- облик %s %s: деталей %d", part, b.id, made))
					LookDraw.set(m, part, nil)
					assert(#m:GetDescendants() == before, "после примерки остались детали")
					for p, c in pairs(colors) do
						assert(p.Color == c[1] and p.Material == c[2] and p.Transparency == c[3] and p.CanCollide == c[4], "после примерки цвет не вернулся: " .. p.Name)
					end
				end
			end
		end
		local hall = houses[race .. "_Citadel"]
		-- модель едет дольше минуты: облик всё равно встаёт сам; стена не возвращается в героя (отчёты dot 429 и 430)
		do
			local id, late = nil, nil
			for name, m in pairs(houses) do
				local extra = Looks.Extra[Looks.id("facade", string.match(name, "^(%a+)_(%a+)$"))]
				local shell = false
				for _, p in ipairs(m:GetDescendants()) do
					shell = shell or p:GetAttribute("HouseShell") == true
				end
				if extra and shell and not string.find(name, "_Citadel$") and (not id or name < id) then
					id = name
				end
			end
			late = houses[id]
			local model = game:GetService("ReplicatedStorage").LookModels:FindFirstChild("Look_House_" .. id)
			local home, wait, spawn, threads = model.Parent, task.wait, task.spawn, {}
			model.Parent = nil
			task.wait = coroutine.yield
			task.spawn = function(f, ...)
				local co = coroutine.create(f)
				table.insert(threads, co)
				assert(coroutine.resume(co, ...))
			end
			local function run(times)
				for _ = 1, times do
					for i = #threads, 1, -1 do
						if coroutine.status(threads[i]) == "dead" then
							table.remove(threads, i)
						else
							assert(coroutine.resume(threads[i]))
						end
					end
				end
			end
			LookDraw.set(late, "facade", id)
			run(400)
			assert(not LookDraw.now(late, "facade") and LookDraw.asked(late, "facade") == id, "облик перестали ждать")
			model.Parent = home
			run(120)
			assert(LookDraw.now(late, "facade") == id, "опоздавшая модель не встала сама")
			local wall = nil
			for _, p in ipairs(late:GetDescendants()) do
				if p:GetAttribute("HouseShell") and p:GetAttribute("LookWas") ~= nil then
					wall = p
				end
			end
			assert(wall or race == "Kingdom", "у второго облика не сняты стены обычного дома: " .. id)
			if race ~= "Kingdom" then
				assert(houses[race .. "_Barracks"]:FindFirstChild("Form"):GetAttribute("HouseShell"), "стены обычной казармы останутся под вторым фасадом")
			end
			if wall then -- у домов Королевства обычные стены остаются
				local Players = game:GetService("Players")
				local me, root = Players.LocalPlayer, Instance.new("Part")
				if not me then
					me = Instance.new("Model")
					Players.LocalPlayer = me
				end
				local was, body = me.Character, Instance.new("Model")
				root.CFrame, root.Parent, body.PrimaryPart = wall.CFrame, body, root
				me.Character = body
				LookDraw.set(late, "facade", nil)
				run(3)
				assert(not wall.CanCollide, "стена вернулась прямо в героя")
				local r, u, l, z = wall.CFrame.RightVector.Y, wall.CFrame.UpVector.Y, wall.CFrame.LookVector.Y, wall.Size / 2
				local tall = math.abs(r) * z.X + math.abs(u) * z.Y + math.abs(l) * z.Z
				if math.max(math.abs(r), math.abs(u), math.abs(l)) > 0.99 then -- рост героя (отчёт dot 457), только у ровно стоящей детали
					root.CFrame = CFrame.new(wall.Position - Vector3.new(0, tall + 2, 0))
					run(2)
					assert(not wall.CanCollide, "деталь стала твёрдой, пока в ней голова героя")
					root.CFrame = CFrame.new(wall.Position + Vector3.new(0, tall + 3, 0))
					run(2)
					assert(wall.CanCollide, "деталь под ногами героя не стала твёрдой")
					-- низкий герой: до пола 2,2 вместо 3 (отчёт dot 466)
					local human = Instance.new("Humanoid")
					human.RigType, human.HipHeight, root.Size, human.Parent = Enum.HumanoidRigType.R15, 1.4, Vector3.new(2, 1.6, 1), body
					LookDraw.set(late, "facade", id)
					run(60)
					assert(not wall.CanCollide, "второй облик не снял стену")
					root.CFrame = CFrame.new(wall.Position + Vector3.new(0, tall + 2.2, 0))
					LookDraw.set(late, "facade", nil)
					run(3)
					assert(wall.CanCollide, "деталь под ногами низкого героя не стала твёрдой")
					print("-- рост героя: " .. id .. " проверен")
				end
				root.CFrame += Vector3.new(0, 200, 0)
				run(2)
				assert(wall.CanCollide, "стена не стала твёрдой, когда герой отошёл")
				me.Character = was
				print("-- опоздавшая модель и герой в стене: " .. id .. " проверен")
			end
			LookDraw.set(late, "facade", nil)
			task.wait, task.spawn = wait, spawn
		end
		-- лестница на крышу главной башни: перед ней и над парапетом свободно с обычным и со вторым фасадом
		for _, id in ipairs({ "", race .. "_Citadel" }) do
			LookDraw.set(hall, "facade", id ~= "" and id or nil)
			assert(id == "" or hall:FindFirstChild("Look_facade"), "второй фасад башни не встал")
			local steps = nil
			for _, p in ipairs(hall:GetDescendants()) do
				if p.ClassName == "TrussPart" and p.CanCollide then
					assert(not steps, "две лестницы на крышу")
					steps = p
				end
			end
			assert(steps, "нет лестницы на крышу")
			local at, top = steps.CFrame, steps.Size.Y / 2
			-- места для героя: снаружи лестницы по всей высоте и над ней по пути на крышу
			local rooms = { { Vector3.new(0, 0.7, 2.1), Vector3.new(2, 2 * top - 1.5, 2) }, { Vector3.new(0, top + 2.6, -1.5), Vector3.new(2, 4.6, 6) } }
			for _, p in ipairs(holder:GetDescendants()) do
				if p:IsA("BasePart") and p.CanCollide and p ~= steps then
					for i, r in ipairs(rooms) do
						local q, a = at:PointToObjectSpace(p.Position), at:ToObjectSpace(p.CFrame)
						local h = p.Size / 2
						local function half(v)
							return math.abs(a.XVector[v]) * h.X + math.abs(a.YVector[v]) * h.Y + math.abs(a.ZVector[v]) * h.Z
						end
						local free = math.abs(q.X - r[1].X) >= half("X") + r[2].X / 2 or math.abs(q.Y - r[1].Y) >= half("Y") + r[2].Y / 2
							or math.abs(q.Z - r[1].Z) >= half("Z") + r[2].Z / 2
						assert(free, string.format("лестницу на крышу (%s) закрывает %s, место %d: %.1f %.1f %.1f", id, p.Name, i, q.X, q.Y, q.Z))
					end
				end
			end
			-- со своей лестницей: с пола крыши до мостика идёт пологий настил без ступеней, и над ним свободно
			if steps.Name == "LookLadder" then
				local ramp, deck, roof = nil, nil, hall:FindFirstChild("RoofFloor", true)
				for _, p in ipairs(hall.Look_facade:GetDescendants()) do
					if p.Name == "LookBody" and p.Transparency == 0 then
						if math.abs(p.CFrame.UpVector.Y) < 0.99 then
							ramp = p
						else
							deck = p
						end
					end
				end
				local s = ramp.Size / 2
				local a, c = ramp.CFrame * Vector3.new(-s.X, s.Y, 0), ramp.CFrame * Vector3.new(s.X, s.Y, 0)
				local floorY, deckY = roof.Position.Y + roof.Size.Y / 2, deck.Position.Y + deck.Size.Y / 2
				assert(math.abs(math.min(a.Y, c.Y) - floorY) < 0.15 and math.abs(math.max(a.Y, c.Y) - deckY) < 0.05,
					string.format("настил не сходится с крышей или мостиком: %.2f..%.2f, крыша %.2f, мостик %.2f", a.Y, c.Y, floorY, deckY))
				for t = 0, 1, 0.1 do
					local mid = a:Lerp(c, t) + Vector3.new(0, 3, 0)
					for _, p in ipairs(holder:GetDescendants()) do
						if p:IsA("BasePart") and p.CanCollide and p ~= ramp then
							local q = p.CFrame:PointToObjectSpace(mid)
							local h = p.Size / 2
							assert(math.abs(q.X) >= h.X + 0.9 or math.abs(q.Y) >= h.Y + 0.9 or math.abs(q.Z) >= h.Z + 0.9,
								string.format("над настилом %s мешает %s, %.1f", id, p.Name, t))
						end
					end
				end
			end
			print(string.format("-- лестница на крышу свободна: %s %s, высота %.0f", race, id, steps.Size.Y))
		end
		LookDraw.set(hall, "facade", nil)
		local desk = hall:FindFirstChild("ArchitectDesk", true)
		assert(desk and desk:FindFirstChild("Handle"), "в главной башне нет стола архитектора")
		local frame, size = hall:GetAttribute("InteriorFrame"), hall:GetAttribute("InteriorSize")
		local lo, hi = Vector3.new(math.huge, 0, math.huge), Vector3.new(-math.huge, 0, -math.huge)
		for _, p in ipairs(desk:GetDescendants()) do
			if p:IsA("BasePart") then
				local q = frame:PointToObjectSpace(p.Position)
				lo, hi = Vector3.new(math.min(lo.X, q.X), 0, math.min(lo.Z, q.Z)), Vector3.new(math.max(hi.X, q.X), 0, math.max(hi.Z, q.Z))
			end
		end
		assert(lo.X > -size.X / 2 + 0.8 and hi.X < size.X / 2 - 0.8, string.format("стол архитектора в стене: %.1f..%.1f при комнате %.1f", lo.X, hi.X, size.X))
		local handle = frame:PointToObjectSpace(desk.Handle.Position)
		assert(math.abs(handle.X) < math.abs((lo.X + hi.X) / 2), "к столу архитектора подходят не со стороны зала")
		for _, d in ipairs(hall:GetDescendants()) do
			assert(d.Name ~= race .. "_WarTable", "стол с картой стоит там же, где стол архитектора")
		end
		if show == "-looks" then -- для картинки: castledecor@Kingdom-looks
			for id, m in pairs(houses) do
				LookDraw.set(m, "facade", id)
				LookDraw.set(m, "interior", id)
			end
		end
	end
	if show == "" then
		-- игрок вошёл раньше, чем приехала мебель из облака: купленная комната не встаёт поверх простой (отчёт dot 427)
		for _, m in ipairs(store:GetChildren()) do
			if HDModels.Decor[m.Name] then
				m:Destroy()
			end
		end
		local late = Instance.new("Folder")
		late.Parent = workspace
		Visuals.buildHomeCastle(race, CFrame.new(900, Map.BaseHeight, 0), late)
		local LookDraw, Rooms, rooms = require("LookDraw"), require("LookRooms"), 0
		local wait = task.wait
		task.wait = function() end
		for _, m in ipairs(late:GetDescendants()) do
			local id = m:GetAttribute("Look")
			if id and Rooms.List[id] and m:GetAttribute("InteriorFrame") then
				LookDraw.set(m, "interior", id)
				assert(m:FindFirstChild("Look_interior"), "вторая комната не встала: " .. id)
				rooms += 1
				local frame, size, left = m:GetAttribute("InteriorFrame"), m:GetAttribute("InteriorSize"), {}
				for _, p in ipairs(m.Interior:GetDescendants()) do
					if p:IsA("BasePart") and p.Transparency < 1 and not p:FindFirstAncestor("ArchitectDesk") then
						local q = frame:PointToObjectSpace(p.Position)
						if math.abs(q.X) < size.X / 2 - 0.6 and math.abs(q.Z) < size.Z / 2 - 0.6 and q.Y > 0.4 and q.Y < size.Y - 0.6 then
							table.insert(left, string.format("%s %.1f %.1f %.1f", p.Name, q.X, q.Y, q.Z))
						end
					end
				end
				assert(#left <= 1, "под второй комнатой " .. id .. " осталась простая мебель: " .. table.concat(left, "; ")) -- одна: лампа комнаты
			end
		end
		task.wait = wait
		assert(rooms > 0, "ни одной комнаты для проверки")
		late:Destroy()
	end
	for _, d in ipairs(holder:GetDescendants()) do -- для картинки с настоящими моделями (Blender)
		if d.Name == "Shell" or d.Name == "HDPart" then
			local m = d.Parent
			local cf = d.CFrame
			print(string.format("-- hd|%s|%.3f,%.3f,%.3f|%s", m.Name, d.Size.X, d.Size.Y, d.Size.Z, table.concat({ cf:GetComponents() }, ",")))
		end
	end
end

if SCENARIO == "props" then
	-- Мелочи мира из облака: вместо настоящих мешей — заготовки из деталей с именами Prop_*.
	-- Заготовки нарочно в 4 раза крупнее, висят в воздухе и у изгороди лежат вдоль Z с Yaw 90.
	-- Задний ряд (z = -14) — старые модели из деталей, передний (z = 0) — HD на их месте.
	local Kit = require("Kit")
	local Nature = require("Nature")
	local HDModels = require("HDModels")
	local folder = Instance.new("Folder")
	folder.Parent = workspace
	local ground = Instance.new("Part")
	ground.Size = Vector3.new(150, 1, 40)
	ground.CFrame = CFrame.new(0, -0.5, -6)
	ground.Color = Color3.fromRGB(96, 124, 62)
	ground.Parent = folder
	local names = { "Oak", "Pine", "Birch", "DeadTree", "Bush", "Rocks", "Stump", "Log", "Fence" }
	local function row(z)
		local rng = Random.new(7)
		local x = -60
		local out = {}
		for _, what in ipairs(names) do
			local sub = Instance.new("Folder")
			sub.Parent = folder
			local k = Kit.new(sub, CFrame.new(x, 0, z), 1, nil)
			if what == "Fence" then
				if not HDModels.prop(k, "Fence", rng) then
					k.box(6.6, 3.2, 0.6, 0, 1.6, 0, Color3.fromRGB(120, 90, 60), Enum.Material.Wood) -- старая изгородь локальна в Roads
				end
			else
				local fn = Nature[string.lower(string.sub(what, 1, 1)) .. string.sub(what, 2)]
				fn(k, rng)
			end
			out[what] = sub
			x += 15
		end
		return out
	end
	row(-14)
	local store = Instance.new("Folder")
	store.Name = "HDModels"
	store.Parent = game:GetService("ServerStorage")
	local palette = { Color3.fromRGB(110, 80, 50), Color3.fromRGB(70, 130, 60), Color3.fromRGB(140, 140, 130) }
	for i, what in ipairs(names) do
		local m = Instance.new("Model")
		m.Name = "Prop_" .. what
		local box = HDModels.PropBox[what]
		local sx, sy, sz = box[1] * 4, box[2] * 4, box[3] * 4
		if what == "Fence" then
			m:SetAttribute("Yaw", 90)
			sx, sz = sz, sx
		end
		local base = Vector3.new(200, 80, 200)
		local p = Instance.new("Part")
		p.Size = Vector3.new(sx * 0.3, sy * 0.5, sz * 0.3)
		p.CFrame = CFrame.new(base + Vector3.new(0, sy * 0.25, 0))
		p.Color = palette[1]
		p.Parent = m
		local q = Instance.new("Part")
		q.Size = Vector3.new(sx, sy * 0.5, sz)
		q.CFrame = CFrame.new(base + Vector3.new(0, sy * 0.75, 0))
		q.Color = palette[(i % 2) + 2]
		q.Parent = m
		m.Parent = store
	end
	local hd = row(0)
	for _, what in ipairs(names) do
		local sub = hd[what]
		local m = sub:FindFirstChildWhichIsA("Model")
		local box = HDModels.PropBox[what]
		if not m then
			print("ОШИБКА: нет HD-модели " .. what)
		else
			local lo, hi = math.huge, -math.huge
			local lx, hx, lz, hz = math.huge, -math.huge, math.huge, -math.huge
			for _, d in ipairs(m:GetDescendants()) do
				if d:IsA("BasePart") then
					lo = math.min(lo, d.Position.Y - d.Size.Y / 2)
					hi = math.max(hi, d.Position.Y + d.Size.Y / 2)
					local ex = math.abs(d.CFrame.RightVector.X) * d.Size.X + math.abs(d.CFrame.LookVector.X) * d.Size.Z
					local ez = math.abs(d.CFrame.RightVector.Z) * d.Size.X + math.abs(d.CFrame.LookVector.Z) * d.Size.Z
					lx, hx = math.min(lx, d.Position.X - ex / 2), math.max(hx, d.Position.X + ex / 2)
					lz, hz = math.min(lz, d.Position.Z - ez / 2), math.max(hz, d.Position.Z + ez / 2)
				end
			end
			print(string.format("-- %s: низ %.2f, высота %.1f (габарит %.1f), ширина X %.1f, длина Z %.1f", what, lo, hi - lo, box[2], hx - lx, hz - lz))
		end
	end
end

if SCENARIO == "arenaview" or SCENARIO == "arenatop" then
	-- Постройки Арены для картинок: подземелье с занятыми местами и спящими боссами, арена со зрителями.
	-- arenatop — подземелье без потолка, вид сверху.
	local Map, Rules = require("ArenaMap"), require("TrialRules")
	local Monsters = require("Monsters")
	local folder = Instance.new("Folder")
	folder.Name = "TrialCorridors"
	folder.Parent = workspace
	local hub = require("Hypogeum").build(Vector3.new(0, 40, 1500), folder)
	for i, owner in ipairs({ { name = "ilias", race = "Kingdom", weapon = 6, line = "Молот · урон 53" }, { name = "Аня", race = "Temple", weapon = 3, line = "Меч · урон 20" },
		{ name = "Борис", race = "Midnight", weapon = 9, line = "Клинок · урон 150" }, { name = "Вера", race = "Pirates", weapon = 1, line = "Палка · урон 10" } }) do
		require("Hypogeum").dressSpot(hub.spots[i], owner)
	end
	for hall, def in ipairs(Rules.Levels) do
		for _, e in ipairs(def.soon and {} or def.pack) do
			Monsters.sleeper(e[1], hub.at * Map.bed(hall, e[2], e[3]), hub.sleepers)
		end
	end
	Monsters.seller(hub.seller, hub.model)
	local count = 0
	for _, d in ipairs(folder:GetDescendants()) do
		count += d:IsA("BasePart") and 1 or 0
	end
	print("-- подземелье: " .. count .. " деталей")
	if SCENARIO == "arenatop" then
		hub.model.Ceiling:Destroy()
		for _, d in ipairs(hub.model:GetDescendants()) do
			if d.Name == "Beam" or d.Name == "Hatch" then
				d:Destroy()
			end
		end
	else
		local arena = require("Arena").build(Vector3.new(0, 110, 1500), folder, "Arena_1")
		local n = 0
		for _, d in ipairs(arena.model:GetDescendants()) do
			n += d:IsA("BasePart") and 1 or 0
		end
		print("-- арена: " .. n .. " деталей")
		local viewer = Instance.new("Player")
		Instance.new("PlayerGui").Parent = viewer
		game:GetService("Players").LocalPlayer = viewer
		local Crowd = require("ArenaCrowd")
		Crowd.fill(arena.at)
		print("-- зрителей: " .. Crowd.count())
	end
end

if SCENARIO == "trials" or SCENARIO == "trialintro" then
	-- Арена без Studio. trials — прогон логики: вход, палка, манекен, платформы, бой на время, победа, проигрыш,
	-- гибель, бой группой, выход и начало матча.
	local clock = 1000
	os = setmetatable({ clock = function() return clock end }, { __index = os })
	local actions = {}
	local function at(delay, f)
		table.insert(actions, { t = clock + delay, f = f })
	end
	local function runDue()
		local again = true
		while again do
			again = false
			for i, a in ipairs(actions) do
				if a.t <= clock then
					table.remove(actions, i)
					a.f()
					again = true
					break
				end
			end
		end
	end
	task.wait = function(t)
		clock += (t or 0.03)
		runDue()
	end
	task.spawn = function(f, ...)
		return f(...)
	end
	task.delay = function(d, f, ...)
		local args = table.pack(...)
		at(d or 0, function()
			f(table.unpack(args, 1, args.n))
		end)
	end
	local RunService = game:GetService("RunService")
	-- шаг мира: часы вперёд, отложенные дела, Heartbeat
	local function step(seconds)
		local n = math.max(1, math.floor(seconds / 0.1 + 0.5))
		for _ = 1, n do
			clock += 0.1
			runDue()
			RunService.Heartbeat:__fire(0.1)
		end
	end

	local PlayersService = game:GetService("Players")
	local list = {}
	rawset(PlayersService, "__players", list)
	rawset(PlayersService, "GetPlayerFromCharacter", function(_, m)
		for _, p in ipairs(list) do
			if p.Character == m then
				return p
			end
		end
		return nil
	end)
	local A = Instance.new("Player")
	A.Name = "Аня"
	A.UserId = 101
	A.Parent = PlayersService
	table.insert(list, A)

	local function newBody()
		local body = Instance.new("Model")
		body.Name = A.Name
		local hum = Instance.new("Humanoid")
		hum.MaxHealth, hum.Health, hum.WalkSpeed = 120, 120, 16
		hum.FloorMaterial = Enum.Material.Slate
		hum.Parent = body
		local root = Instance.new("Part")
		root.Name = "HumanoidRootPart"
		root.CFrame = CFrame.new(-46, 14, 0)
		root.AssemblyLinearVelocity = Vector3.zero
		root.Parent = body
		local hand = Instance.new("Part")
		hand.Name = "RightHand"
		hand.Size = Vector3.new(1, 1, 1)
		hand.CFrame = root.CFrame
		hand.Parent = body
		local sword = Instance.new("Model")
		sword.Name = "HeroSword"
		local blade = Instance.new("Part")
		blade.Name = "Blade"
		blade.Parent = sword
		sword.PrimaryPart = blade
		sword.Parent = body
		body.PrimaryPart = root
		body.Parent = workspace
		return body, hum, root
	end

	getmetatable(A).LoadCharacter = function() end -- нового героя проверка ставит сама
	local Heroes = require("Heroes")
	local mine -- данные игрока A: сервер без Profiles берёт их из ProfileSchema.defaults
	do
		local S = require("ProfileSchema")
		local make = S.defaults
		S.defaults = function()
			local d = make()
			mine = mine or d
			return d
		end
	end
	local Trials = require("Trials")
	local Rules = require("TrialRules")
	local RS = game:GetService("ReplicatedStorage")
	local Attack = RS:FindFirstChild("HeroRemotes").Attack.OnServerEvent
	local Action = RS:FindFirstChild("HeroRemotes").Action.OnServerEvent
	local Request = RS:FindFirstChild("TrialRemotes").Request.OnServerEvent

	local body, hum, root = newBody()
	A.Character = body

	local function last(remote, pred)
		for i = #__FIRED, 1, -1 do
			local f = __FIRED[i]
			if f.remote == remote and f.player == A and (not pred or pred(f.data)) then
				return f.data
			end
		end
		return nil
	end
	local checks = {}
	local function check(name, ok)
		table.insert(checks, (ok and "да " or "НЕТ ") .. name)
		assert(ok, "арена: " .. name)
	end
	-- встать перед целью на расстоянии d и смотреть на неё
	local function faceTo(model, d)
		local p = model.PrimaryPart.Position
		local from = Vector3.new(p.X, root.Position.Y, p.Z - d)
		root.CFrame = CFrame.lookAt(from, Vector3.new(p.X, from.Y, p.Z))
	end
	local Map, Arena = require("ArenaMap"), require("ArenaRules")
	local function hub()
		return workspace:FindFirstChild("TrialCorridors"):FindFirstChild("Hypogeum")
	end
	-- арена, на которой сейчас игрок
	local function arena()
		local st = last("State")
		return st and st.arena and workspace:FindFirstChild("TrialCorridors"):FindFirstChild(st.arena)
	end
	-- встать на платформу арки hall; r — корень героя
	local function onPad(hall, r)
		(r or root).CFrame = CFrame.new(hub().Floor.Position.X, 41, 1500) * Map.pad(hall) * CFrame.new(0, 3, 0)
		step(0.2)
	end
	-- один на платформе: «Начать» и отсчёт
	local function go(hall)
		onPad(hall)
		Request:__fire(A, "start")
		step(Arena.COUNTDOWN + 0.2)
	end
	local function beasts()
		local list = {}
		for _, m in ipairs(arena() and arena():GetChildren() or {}) do
			if m:GetAttribute("TrialMonster") then
				table.insert(list, m)
			end
		end
		return list
	end

	-- Подробные модели существ: заготовки, как их отдаёт загрузчик (другой масштаб, кости повёрнуты как попало).
	-- trials@hd — вся проверка с ними; trialintro с буквой h в конце — их рисует render.py (папка в CREEP_GLB).
	if RACE and (RACE == "hd" or string.sub(RACE, -1) == "h") then
		local B, Shapes = require("TrialBosses"), require("CreepShapes")
		local store = Instance.new("Folder")
		store.Name = "HDModels"
		store.Parent = game:GetService("ServerStorage")
		PART_CLASSES.MeshPart = true
		local rng = Random.new(3)
		for name, look in pairs({ Creep_Wolf = "wolf", Creep_WolfLeader = "wolf", Creep_Boar = "boar", Creep_Golem = "golem", Creep_Troll = "troll", Creep_Ogre = "ogre", Boss_Minotaur = "minotaur", Boss_Robot = "robot", Boss_City = "city", Boss_Gravedigger = "gravedigger", Boss_Paladin = "paladin", Boss_Yeti = "yeti", Boss_Fakir = "fakir", Boss_Juggler = "juggler", Boss_Drummer = "drummer" }) do
			local sh, K = Shapes[name] or { size = { 1, 1, 1 } }, 0.37
			local tpl = Instance.new("Model")
			tpl.Name = name
			local mesh = Instance.new("MeshPart")
			mesh.Name = "Creep"
			mesh.Size = Vector3.new(sh.size[1], sh.size[2], sh.size[3]) * K
			mesh.CFrame = CFrame.new(5, 9, -3)
			mesh.Parent = tpl
			mesh:SetAttribute("Creep", name)
			local names = B.joints(look, 1)
			if B.byClips(look) then
				names = require("BossClips").has(look) and require("BossClips").names(look) or {}
			elseif look == "wolf" or look == "boar" then -- спина, колени, стопы и пасть
				names = require("BeastPose").skeleton(look == "boar").at
			elseif look == "ogre" then
				names = require("OgrePose").BONES
			else -- локти, кисти, пальцы и лицо
				names = require("GiantPose").skeleton(look).at
			end
			for bone in pairs(names) do
				local b = Instance.new("Bone")
				b.Name = bone
				b.CFrame = CFrame.Angles(rng:NextNumber(-3, 3), rng:NextNumber(-1, 1), rng:NextNumber(-3, 3))
				b.Parent = mesh
			end
			tpl.Parent = store
		end
		local meshes = table.clone(require("ArenaShapes"))
		for name, size in pairs({ Lobby_CastleWall = { 58, 64, 12 }, Lobby_WallTower = { 22.1, 64, 22.1 }, Lobby_Keep = { 142.2, 285.4, 80.9 }, Lobby_BellTower = { 30, 146, 30 },
			Lobby_Cathedral = { 96, 135, 88 }, Lobby_House = { 22.3, 39.3, 18.3 }, Lobby_House_2 = { 21.1, 39.2, 19.4 }, Lobby_House_3 = { 22.3, 39.3, 18.1 },
			Lobby_House_4 = { 21.1, 39.2, 19.4 }, Lobby_HouseBig = { 39.4, 53.4, 34.1 }, Lobby_HouseBig_2 = { 39.4, 53.4, 34.1 }, Lobby_HouseBig_3 = { 39.4, 53.4, 34.1 } }) do
			meshes[name] = { size = size } -- город за ареной собран из построек лобби
		end
		for name, sh in pairs(meshes) do -- сетки арены: загрузчик разворачивает их лицом назад
			local tpl, mesh = Instance.new("Model"), Instance.new("MeshPart")
			tpl.Name = name
			tpl:SetAttribute("Yaw", 180)
			mesh.Name = "Mesh"
			mesh:SetAttribute("Mesh", name)
			mesh.Size = Vector3.new(sh.size[1], sh.size[2], sh.size[3])
			mesh.MeshId = "rbxassetid://1"
			mesh.CFrame = CFrame.new(1, 2, 3) * CFrame.Angles(0, math.pi, 0)
			mesh.Parent = tpl
			tpl.Parent = store
		end
	end

	-- trials@hd: постройка деталями для tools/arena/scene_game.py — строки «-- деталь|вид|имя|место|поворот|размер|цвет|светится»
	local function dump(tag, root)
		for _, p in ipairs(root:GetDescendants()) do
			if p:IsA("BasePart") and p.Transparency < 0.9 then
				local look = p:FindFirstChildOfClass("SurfaceAppearance")
				local col, cf, sz = look and look.Color or p.Color, p.CFrame, p.Size
				local r = { cf:GetComponents() }
				print(string.format("-- деталь|%s|%s|%s|%.4f,%.4f,%.4f|%s|%.3f,%.3f,%.3f|%.3f,%.3f,%.3f|%s", tag, p:GetAttribute("Mesh") or tostring(p.Shape or "Block"), p.Name,
					r[1], r[2], r[3], table.concat(r, ",", 4), sz.X, sz.Y, sz.Z, col.R, col.G, col.B, tostring(p.Material)))
			elseif p:IsA("Light") then
				local at = p.Parent.CFrame.Position
				print(string.format("-- свет|%s|%s|%.2f,%.2f,%.2f|%.2f,%.2f,%.2f|%.1f|%.2f", tag, p.ClassName, at.X, at.Y, at.Z, p.Color.R, p.Color.G, p.Color.B, p.Range, p.Brightness))
			end
		end
	end

	check("вход закрыт, пока игрок в матче", (function()
		A:SetAttribute("MatchSide", 1)
		local ok = Trials.enter(A) == false
		A:SetAttribute("MatchSide", nil)
		return ok
	end)())
	check("вход открыт из лобби", Trials.enter(A) == true and Trials.isInside(A) and A:GetAttribute("InTrials") == true)
	local c = hub()
	check("подземелье построено", c ~= nil)
	do -- угол платформы — тоже платформа, шаг за край уже нет
		local before = root.CFrame
		onPad(1)
		root.CFrame *= CFrame.new(5.8, 0, 5.8)
		step(0.2)
		check("в углу платформы герой на платформе", last("State").pad ~= nil and last("State").pad.hall == 1)
		onPad(1)
		root.CFrame *= CFrame.new(0, 0, 9)
		step(0.2)
		check("за краем платформы герой уже не на ней", last("State").pad == nil)
		root.CFrame = before
		step(0.2)
	end
	do -- герой с низкими ногами (HipHeight 0,86) упирается в любую ступеньку: путь от входа до середины платформы ровный
		local steps = 0
		for _, d in ipairs(c:GetDescendants()) do
			if d:IsA("BasePart") and d.CanCollide then
				local y, z = d.Position.Y, d.Size
				local top, low = y + z.Y / 2 - c:FindFirstChild("Floor").Position.Y - 1, y - z.Y / 2 - c:FindFirstChild("Floor").Position.Y - 1
				if top > 0.05 and low < 5 then
					for hall = 1, Map.CELLS do
						for r = 70, 98, 0.5 do -- от решётки через арку в галерею
							local at = d.CFrame:PointToObjectSpace((CFrame.new(0, 40, 1500) * Map.at(hall, r)).Position + Vector3.new(0, d.Position.Y - 40, 0))
							steps += math.abs(at.X) < z.X / 2 + 1.5 and math.abs(at.Z) < z.Z / 2 + 1.5 and 1 or 0
						end
					end
				end
			end
		end
		check("к платформе ведёт ровный пол без ступенек (" .. steps .. ")", steps == 0)
	end
	local nParts, nSleep, lights = 0, 0, 0
	local beds = c:FindFirstChild("Sleepers")
	if RACE == "hd" then
		dump("hall", c)
		local arena = require("Arena").build(Vector3.new(0, 110, 1500), workspace, "ArenaShow")
		local seats = Instance.new("Folder")
		local rng, models = Random.new(7), RS:FindFirstChild("ArenaModels")
		check("зрители розданы клиенту в двух позах", models ~= nil and #models:GetChildren() == 16)
		for _, at in ipairs(Map.seats(0.6)) do
			local p = models:FindFirstChild("Arena_Crowd_" .. rng:NextInteger(1, 8) .. (rng:NextNumber() < 0.6 and "_Up" or "")):Clone()
			p.CFrame = arena.at * at * p.CFrame
			p.Parent = seats
		end
		dump("arena", arena.model)
		dump("arena", seats)
		local leaves, m = 0, arena.model
		for _, d in ipairs(m:GetChildren()) do
			leaves += d.Name == "GateLeaf" and d:FindFirstChild("Arena_Leaf") and 1 or 0
		end
		check("створки ворот, рука глашатая и платформа на месте", leaves == 2 and m.Herald.ArmR:GetAttribute("Shoulder") ~= nil and m:FindFirstChild("LiftSkin") ~= nil)
		local nArena = 0
		for _, d in ipairs(m:GetDescendants()) do
			nArena += d:IsA("BasePart") and d.Transparency < 1 and 1 or 0
		end
		check("на арене не больше 900 видимых деталей (" .. nArena .. ")", nArena <= 900)
		m:Destroy()
	end
	for _, d in ipairs(c:GetDescendants()) do
		if d:IsA("BasePart") then
			if d:IsDescendantOf(beds) then
				nSleep += 1
				check("спящий стоит на якоре и не мешает ходить", d.Anchored and not d.CanCollide)
				table.remove(checks)
			else
				nParts += 1
			end
		elseif d.ClassName == "PointLight" then
			lights += 1
		end
	end
	check("в подземелье не больше 1200 деталей (" .. nParts .. ")", nParts <= 1200) -- было 1000, когда арок было десять
	check("спящие боссы не больше 280 деталей (" .. nSleep .. ")", nSleep <= 280)
	check("источников света не больше 60 (" .. lights .. ")", lights <= 60)
	do -- спящие стоят во всех клетках, по одному на каждое существо
		local want = 0
		for _, def in ipairs(Rules.Levels) do
			want += def.soon and 0 or #def.pack
		end
		check("боссы уже за решётками (" .. #beds:GetChildren() .. ")", #beds:GetChildren() == want)
		for _, m in ipairs(beds:GetChildren()) do
			check("спящий не считается целью", not m:GetAttribute("TrialMonster") and m:FindFirstChildOfClass("Humanoid") == nil)
			table.remove(checks)
			-- ни одна часть не под полом: нижняя точка повёрнутого бруска
			check("клиент знает, где туловище спящего", m:GetAttribute("BodyFrame") ~= nil and m:GetAttribute("Look") ~= nil)
			table.remove(checks)
			if RACE == "hd" then
				check("спящий в подробной модели: " .. m.Name, m:FindFirstChild("HD") ~= nil and m:FindFirstChild("Head") == nil)
				table.remove(checks)
			end
			for _, p in ipairs(m:FindFirstChild("HD") and {} or m:GetChildren()) do -- подробные проверяет bosses.py
				local cf, size = p.CFrame, p.Size
				local half = (math.abs(cf.RightVector.Y) * size.X + math.abs(cf.UpVector.Y) * size.Y + math.abs(cf.ZVector.Y) * size.Z) / 2
				local low = cf.Y - half - (c.Floor.Position.Y + 1)
				check(string.format("%s: %s не ниже пола (%.2f)", m.Name, p.Name, low), low > -0.45)
				table.remove(checks)
			end
		end
	end
	check("герой перенесён к своему манекену", root.Position.Z > 1000)
	do
		local spots = 0
		for _, m in ipairs(c:GetChildren()) do
			spots += m.Name == "Spot" and 1 or 0
		end
		check("мест бойцов 12, арок 14", spots == 12 and #Map.Spots == 12 and Map.CELLS == #Rules.Levels)
		check("первая арка прямо в главной комнате, остальные по порядку налево", (Map.at(1, Map.RING_IN).Position - Vector3.new(0, 0, Map.HALL.z1)).Magnitude < 0.01
			and Map.pad(2).Position.X > 60 and Map.pad(Map.CELLS).Position.X < -60)
		check("портал в лобби напротив лавки огра", Map.EXIT.Position.X > 55 and Map.SELLER.Position.X < -45 and math.abs(Map.EXIT.Position.Z - Map.SELLER.Position.Z) < 8
			and Map.EXIT.LookVector.X < -0.99)
		for i = 1, Map.CELLS do
			local m = Map.pad(i).Position
			for k = i + 1, Map.CELLS do
				if (m - Map.pad(k).Position).Magnitude < Map.PAD_REACH * 2 + 6 then
					error("платформы " .. i .. " и " .. k .. " слишком близко")
				end
			end
			local back = (Map.before(i).Position - m).Magnitude
			check("после боя герой стоит у арки, но не на платформе", back > Map.PAD_REACH + 4 and back < 24)
			table.remove(checks)
		end
	end
	-- оружие героя (меч или посох мага): прозрачность всех его деталей, если она одна; иначе -1
	local function weaponAlpha(b)
		local w, a = b:FindFirstChild("HeroSword"), nil
		for _, d in ipairs(w and w:GetDescendants() or {}) do
			if d:IsA("BasePart") then
				if a ~= nil and a ~= d.Transparency then
					return -1
				end
				a = d.Transparency
			end
		end
		return a
	end
	check("в руке оружие Арены, меч спрятан", body:FindFirstChild("TrialStick") ~= nil and weaponAlpha(body) == 1)
	check("интерфейс получил состояние", last("State", function(d) return d.inside end) ~= nil)

	local Bosses = require("TrialBosses")
	if SCENARIO == "trialintro" then
		-- Выход босса целиком: сервер и настоящий клиентский скрипт вместе, кадр в заданную секунду
		local hall, second, short = string.match(RACE or "5:4.2", "(%d+):([%d%.]+)([sdmglcnkeobpw]?)h?") -- w: бой у стены, камера за ней, p: погиб до показа, o: в миг начала показа у игрока нет героя, d и m: через секунду гибель или матч, g: группа, l: второе существо доехало позже, c: «Уменьшение движения», n: музыка скачалась только на 10-й секунде, k: то же, но показ пропущен на 3-й, e: Roblox на английском и картинка имени не скачалась, b: одна кость босса приехала только к 11-й секунде (снимать позже, с «h»)
		hall, second = tonumber(hall), tonumber(second)
		PlayersService.LocalPlayer = A
		workspace.CurrentCamera = Instance.new("Camera")
		A.CameraMinZoomDistance, A.CameraMaxZoomDistance = 0.5, 32
		workspace.CurrentCamera.Focus = CFrame.new()
		workspace.CurrentCamera.CFrame = CFrame.new()
		workspace.CurrentCamera.ViewportSize = Vector2.new(844, 390)
		workspace.CurrentCamera.CameraType = Enum.CameraType.Custom
		local inst = getmetatable(workspace)
		inst.Emit = function() end
		inst.IsLoaded = short ~= "e" and short ~= "n" and short ~= "k" or nil -- музыка «скачалась»
		inst.TextBounds = Vector2.new(400, 50)
		inst.Pause, inst.Resume = function() end, function() end
		game:GetService("LocalizationService").RobloxLocaleId = short == "e" and "en-us" or "ru-ru"
		game:GetService("GuiService").ReducedMotionEnabled = short == "c"
		inst.BindToRenderStep = function(service, _, _, fn)
			service.RenderStepped:Connect(fn)
		end
		workspace.CurrentCamera.FieldOfView = 70
		Enum.RenderPriority = { Camera = { Value = 200 } }
		local pg = Instance.new("PlayerGui")
		pg.Name = "PlayerGui"
		pg.Parent = A
		RS:FindFirstChild("TrialRemotes").Request.FireServer = nil
		for _, name in ipairs({ "HeroCombat", "Stats" }) do -- окно героя и окно, которое игрок открыл сам
			local g = Instance.new("ScreenGui")
			g.Name, g.Enabled = name, true
			g.Parent = pg
		end
		A.CharacterAdded:__fire(body) -- сервер следит за гибелью героя
		require("TrialUI")
		require("ArmouryUI")
		require("TrialBoss")
		require("NightHero")
		do -- музыка: настоящий Audio, из матча ему нужны только события
			local battle = RS:FindFirstChild("BattleRemotes") or Instance.new("Folder")
			battle.Name, battle.Parent = "BattleRemotes", RS
			for _, name in ipairs({ "State", "Fx" }) do
				if not battle:FindFirstChild(name) then
					local e = Instance.new("RemoteEvent")
					e.Name, e.Parent = name, battle
				end
			end
			if not inst.IsLoaded then
				require("SoundLoader").add = function() end -- его ожидание в прогоне двигает часы показа
			end
			require("Audio")
		end
		local State = RS:FindFirstChild("TrialRemotes").State
		local sent = #__FIRED
		local function deliver()
			while sent < #__FIRED do
				sent += 1
				if __FIRED[sent].remote == "State" and __FIRED[sent].player == A then
					State.OnClientEvent:__fire(__FIRED[sent].data)
				end
			end
		end
		local data = require("ProfileSchema").defaults()
		require("Profiles").get = function()
			return data
		end
		data.trials.reached = #Rules.Levels
		if short == "s" then
			data.trials.best[tostring(hall)] = 30
		end
		if short == "g" then -- вчетвером: трое товарищей уже на платформе
			for i, name in ipairs({ "Боря", "Вера", "Гена" }) do
				local p = Instance.new("Player")
				p.Name, p.UserId = name, 200 + i
				p.Parent = PlayersService
				table.insert(list, p)
				p.Character = (newBody())
				Trials.enter(p)
				p.Character.HumanoidRootPart.CFrame = CFrame.new(0, 41, 1500) * Map.pad(hall) * CFrame.new(i * 1.5 - 3, 3, 1)
			end
			PlayersService.GetPlayerByUserId = function(_, id)
				for _, p in ipairs(list) do
					if p.UserId == id then
						return p
					end
				end
			end
		end
		local withMeshes = string.sub(RACE or "", -1) == "h" -- сетки уже стоят: ждать нечего, эти две проверки для кадров без них
		if withMeshes then
			require("ArenaHub")
			step(3)
		end
		if not withMeshes then -- простые детали под сетками видны, пока сетки качаются, и прячутся, когда приехали
			local wall = Instance.new("Part")
			wall.Transparency = 1
			wall:SetAttribute("Plain", 0)
			wall.Parent = workspace.TrialCorridors.Hypogeum
			game:GetService("CollectionService"):AddTag(wall, "ArenaPlain")
			local skins = Instance.new("Folder")
			skins.Name = "ArenaSkins"
			local sample = Instance.new("Part")
			sample.Parent = skins
			skins.Parent = RS
			local during, asked = nil, 0
			local CP, bad = game:GetService("ContentProvider"), true
			local mesh = Instance.new("MeshPart")
			mesh.MeshId = "rbxassetid://777"
			mesh.Parent = skins
			skins.Parent = nil -- папка приедет позже
			CP.GetAssetFetchStatus = function() return bad and Enum.AssetFetchStatus.Failure or Enum.AssetFetchStatus.Success end
			local sand = 0
			CP.PreloadAsync = function(_, list, cb)
				if list[1]:IsA("ImageLabel") or list[1]:IsA("Model") then -- песок и спящие боссы
					sand += list[1]:IsA("ImageLabel") and #list or 0
					cb("", CP.GetAssetFetchStatus())
					return
				end
				during, asked = during or wall.Transparency, asked + #list
				for _, p in ipairs(list) do
					if p:IsA("MeshPart") then
						cb(p.MeshId, CP.GetAssetFetchStatus())
					end
				end
			end
			require("ArenaHub")
			step(3)
			check("папки сеток ещё нет: простые стены видны", wall.Transparency == 0 and asked == 0)
			check("три картинки песка запрошены заранее (" .. sand .. ")", sand >= 3)
			skins.Parent = RS
			RS.ChildAdded:__fire(skins)
			step(2)
			check("сетка не загрузилась: простые стены видны (" .. wall.Transparency .. ", " .. asked .. ")", wall.Transparency == 0 and asked == 2)
			bad = false
			step(5)
			check("пока сетки качаются, стены видны (" .. tostring(during) .. "), потом спрятаны (" .. wall.Transparency .. ")", during == 0 and wall.Transparency == 1 and asked == 4)
			check("песок после сбоя запрошен ещё раз (" .. sand .. ")", sand == 12) -- сеть лежит: просьба и три повтора
			local before = sand
			step(13)
			check("после трёх повторов песок больше не просим", sand == before)
			wall:Destroy()
			skins:Destroy()
		end
		do -- картинки имени босса: как в Roblox, у спрятанной картинки IsLoaded остаётся false, верить можно только ответу загрузчика
			local CP, got = game:GetService("ContentProvider"), inst.IsLoaded and Enum.AssetFetchStatus.Success or Enum.AssetFetchStatus.Failure
			local make = Instance.new
			Instance.new = function(class, ...)
				local d = make(class, ...)
				if class == "ImageLabel" then
					rawset(d, "IsLoaded", false)
				end
				return d
			end
			CP.GetAssetFetchStatus = function() return got end
			CP.PreloadAsync = function(_, list, cb)
				for _, d in ipairs(list) do
					if cb and d.ClassName == "ImageLabel" then
						cb(d.Image, got)
					end
				end
			end
		end
		if not withMeshes then -- чего не видно за стенами, то не рисуется; в лёгкой графике горят только ближние огни
			local h, cam = workspace.TrialCorridors.Hypogeum, workspace.CurrentCamera
			local made = {}
			local function mesh(name, x)
				local p = Instance.new("Part")
				p:SetAttribute("Mesh", name)
				p.Position = cam.CFrame.Position + Vector3.new(x, 0, 0)
				local l = Instance.new("PointLight")
				l.Enabled = true
				l:SetAttribute("KeepInLite", true)
				l.Parent = p
				p.Parent = h
				table.insert(made, p)
				return p, l
			end
			local near, far, wall = mesh("Arena_Straw", 10), mesh("Arena_Straw", 100), mesh("Arena_Hypo_Pier_T", 100)
			local lamps = {}
			for i = 1, 6 do
				local _, l = mesh("Arena_Torch", 1 + i)
				lamps[i] = l
			end
			local Lite = require("LiteMode")
			local was = Lite.isOn()
			local function count()
				local n = 0
				for _, l in ipairs(lamps) do
					n += l.Enabled and 1 or 0
				end
				return n
			end
			onPad(1) -- сервер пришлёт состояние
			deliver()
			Lite.set(true)
			step(3)
			local inLite = count()
			check("ближняя мелочь видна, дальняя нет, стена видна", near.LocalTransparencyModifier ~= 1 and far.LocalTransparencyModifier == 1 and wall.LocalTransparencyModifier ~= 1)
			Lite.set(false)
			step(3)
			check("огней в лёгкой графике " .. inLite .. ", в полной " .. count(), inLite == 4 and count() == 6)
			Lite.set(was)
			for _, p in ipairs(made) do
				p:Destroy()
			end
		end
		deliver()
		do -- доски у арок и огонёк платформы у каждого игрока свои
			data.trials.reached = 5
			onPad(6)
			deliver()
			local boards = {}
			for _, cell in ipairs(c:GetChildren()) do
				if cell.Name == "Cell" then
					boards[cell:GetAttribute("Hall")] = cell.Board.Sign.Text.Text
				end
			end
			check("доска: пятая арка открыта, шестая закрыта", string.find(boards[5], "Босс бьёт вас в 5,1 раза больнее", 1, true) ~= nil and string.find(boards[6], "победите в арке V") ~= nil)
			check("свет подземелья", require("LightDirector").current() == "Hypogeum")
			local w = pg.TrialUI.Platform
			check("закрытая арка: окно объясняет, кнопок нет", w.Visible and not w.Start.Visible and string.find(w.Wait.Text, "арки V") ~= nil)
			check("платформа отмечена: лавка огра закроется", A:GetAttribute("TrialBusy") == "pad")
			data.trials.reached = #Rules.Levels
			root.CFrame = CFrame.new(0, 43, 1410)
			step(0.2)
			deliver()
			check("сошёл с платформы: окна нет", not w.Visible)
			check("сошёл с платформы: отметка снята", A:GetAttribute("TrialBusy") == nil)
			do -- новичок: памятка, строка цели, дорожка и табличка ведут к первой арке, потом к манекену
				require("ArenaGuide")
				local g, fxs = pg.ArenaGuide, workspace:FindFirstChild("ArenaGuide")
				local function tell(s)
					s.inside, s.best = true, s.best or {}
					State.OnClientEvent:__fire(s)
					step(0.6)
				end
				local function arrows()
					local n, onFloor = 0, true
					for _, p in ipairs(fxs:GetChildren()) do
						if p.Name == "Arrow" and p.Position.Y > 0 then
							n += 1
							onFloor = onFloor and math.abs(p.Position.Y - 40.2) < 0.05
						end
					end
					return n, onFloor
				end
				local was_ = root.CFrame
				root.CFrame = CFrame.new(0, 43.5, 1500) * Map.SPAWN
				tell({ entered = true, weapon = 1, reached = 1 })
				check("памятка поверх панели оружия", g.DisplayOrder > (pg.TrialUI.DisplayOrder or 0) and g.Intro.BackgroundTransparency == 0)
				check("новичку при входе памятка", g.Enabled and g.Intro.Visible and not g.Goal.Visible and g.Intro.Ok.Size.Y.Offset >= 44)
				g.Intro.Ok.Activated:__fire()
				check("потом строка цели: первая арка", not g.Intro.Visible and g.Goal.Visible and string.find(g.Goal.Text.Text, "арке I:") ~= nil)
				local n, onFloor = arrows()
				check("дорожка лежит на полу и ведёт к арке (" .. n .. ")", n >= 10 and onFloor and fxs.Goal.Label.Enabled and string.find(fxs.Goal.Label.Text.Text, "Арка I") ~= nil)
				tell({ weapon = 1, reached = 2, best = { 30 }, weaponXp = 260, weaponNeed = 1500 })
				check("строка цели: сколько урона осталось", string.find(g.Goal.Text.Text, "до нового уровня 1 240 урона", 1, true) ~= nil)
				check("оружие слабее арки: цель манекен", string.find(g.Goal.Text.Text, "Бейте свой манекен") ~= nil and fxs.Goal.Label.Text.Text == "Ваш манекен")
				tell({ weapon = 2, reached = 2, best = { 30 } })
				check("оружие подросло: цель вторая арка", string.find(g.Goal.Text.Text, "арка II,") ~= nil and arrows() >= 10)
				tell({ weapon = 2, reached = 2, best = { 30 }, missed = 2 })
				local hidden = not g.Goal.Visible
				step(5.5)
				check("сошёл с платформы: строка цели вернулась сама", hidden and g.Goal.Visible)
				tell({ weapon = 1, reached = 2, best = { 30 }, noSpot = true })
				check("мест нет: строка не зовёт к своему манекену", string.find(g.Goal.Text.Text, "Манекены заняты") ~= nil)
				tell({ weapon = 2, reached = 2, best = { 30 }, pad = { hall = 2, members = {} } })
				check("на платформе подсказки молчат", not g.Goal.Visible and arrows() == 0)
				tell({ weapon = 10, reached = 14, best = { 30, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 30 } })
				check("всё пройдено: цели нет", not g.Goal.Visible and arrows() == 0)
				tell({ weapon = 2, reached = 2, best = { 30 }, outdated = true })
				check("профиль новее сервера: просим перезайти сразу, дорожки нет", g.Goal.Visible and string.find(g.Goal.Text.Text, "Зайдите в игру заново") ~= nil
					and arrows() == 0 and not fxs.Goal.Label.Enabled)
				root.CFrame = was_
			end
			if short ~= "g" then
				onPad(hall)
				Request:__fire(A, "start")
				step(0.4)
				root.CFrame *= CFrame.new(0, 0, 14)
				step(0.2)
				deliver()
				check("сошёл во время отсчёта: окно говорит почему боя нет", w.Visible and string.find(w.Wait.Text, "сошли с платформы") ~= nil and w.Wait.Visible and not w.Start.Visible)
				step(6)
				check("объяснение само исчезает", not w.Visible)
			end
			onPad(hall)
			deliver()
			check("окно платформы: " .. (short == "g" and "не старший ждёт, видна общая сила" or "без группы силы не сравнивает"),
				(string.find(w.Power.Text, "Здоровье босса ×2,8") ~= nil) == (short == "g") and w.Wait.Visible == (short == "g"))
			check("окно платформы: длинное имя кончается многоточием, а не пропадает", not w.Power.TextWrapped and not w.Who.TextWrapped
				and w.Power.TextTruncate == Enum.TextTruncate.SplitWord and w.Wait.TextWrapped)
			check("окно платформы: старший видит кнопки под палец", short == "g" or w.Visible and w.Start.Visible and w.Size4.Visible and w.Friends.Visible
				and w.Start.Size.Y.Offset >= 44 and w.Size1.Size.X.Offset >= 44 and w.Size.Y.Offset <= 180 and not w.Wait.Visible)
			for _, o in ipairs(w:GetChildren()) do
				if o.Position and o.Visible then
					local x0, y0 = o.Position.X.Offset, o.Position.Y.Offset
					local x1 = o.Size.X.Scale > 0 and x0 + w.Size.X.Offset + o.Size.X.Offset or x0 + o.Size.X.Offset
					check("окно платформы: " .. o.Name .. " внутри окна", x0 >= 0 and x1 <= w.Size.X.Offset and y0 + o.Size.Y.Offset <= w.Size.Y.Offset)
					table.remove(checks)
					print(string.format("-- box|%s|%d|%d|%d|%d|%s", o.Name, x0, y0, x1 - x0, o.Size.Y.Offset, tostring(o.Text)))
				end
			end
		end
		go(hall)
		c = arena()
		check("бой начат", c ~= nil and #beasts() == #Rules.Levels[hall].pack)
		for _, m in ipairs(beasts()) do
			m.PrimaryPart.AssemblyLinearVelocity = Vector3.zero
		end
		if short == "o" then
			local body = A.Character
			A.Character = nil
			deliver()
			check("героя ещё нет: камеру показ не берёт", A:GetAttribute("BossIntro") == nil and not pg.TrialBoss.Skip.Visible)
			A.Character = body
		elseif short == "p" then -- погиб до первого сообщения о показе, товарищи живы
			local hp = hum.Health
			hum.Health = 0
			deliver()
			RunService.RenderStepped:__fire(1 / 30)
			check("погиб до показа: камеру показ не берёт", A:GetAttribute("BossIntro") == nil and not pg.TrialBoss.Skip.Visible)
			local state = table.clone(last("State"))
			state.run = table.clone(state.run)
			state.run.group = { { id = A.UserId, name = "Аня", alive = false }, { id = 7, name = "Боря", alive = true } }
			hum.Health = hp
			State.OnClientEvent:__fire(state)
			RunService.RenderStepped:__fire(1 / 30)
			check("возродился, показ ещё идёт: камера свободна", A:GetAttribute("BossIntro") == nil and not pg.TrialBoss.Skip.Visible)
			State.OnClientEvent:__fire(last("State"))
		end
		deliver()
		-- в бою существ двигает CreepLife лагерей: находит их по метке TrialCreep
		__SIGNALS.PreSimulation = true
		for _, d in ipairs(c:GetDescendants()) do -- заглушка сама место кости в мире не считает
			if d.ClassName == "Bone" then
				d.WorldCFrame = d.Parent.CFrame * d.CFrame
			end
		end
		game:GetService("RunService").Heartbeat.Wait = function() end -- LightDirector пережидает смену неба
		require("CreepLife")
		if string.sub(RACE, -1) == "h" then -- у подробной модели бой виден целиком: клипы, лёд йети, фонарь могильщика
			require("BossLife")
		end
		check("свет арены", require("LightDirector").current() == "Arena" and not pg.TrialUI.Platform.Visible)
		local started = last("State").run.intro.startAt
		local slow, home = nil, nil
		for _, m in ipairs(short == "l" and beasts() or {}) do
			if m:GetAttribute("Waking") == 2 then
				slow, home = m, m.Parent
				m.Parent = nil
			end
		end
		local heard = false
		local lost, socket, stump = nil, nil, nil -- «b»: одна кость босса с клипами приезжает только к 11-й секунде
		if short == "b" then
			lost = beasts()[1]:FindFirstChild("HD"):FindFirstChildWhichIsA("Bone", true)
			socket, lost.Parent = lost.Parent, nil
		end
		while clock - started < second - 1e-6 do
			clock += 1 / 30
			if lost and clock - started > 11 then
				stump = workspace.TrialBossFX:FindFirstChild("BossPuppet")
				check("без одной кости босс всё равно на выходе", stump ~= nil)
				lost.Parent, lost = socket, nil
			end
			if not heard and clock - started >= 2 and short ~= "e" and short ~= "n" and short ~= "k" and short ~= "p" and short ~= "o" then
				heard = true -- отзыв ilias 27.12: с первой секунды показа музыка босса, а не лобби
				local entry, T = require("SoundBank").Music[Bosses.Own[hall].music], Bosses.timing(last("State").run.intro.full, hall)
				local audio = game:GetService("SoundService").GameAudio
				local theme = audio:FindFirstChild("Music_" .. Bosses.Own[hall].music)
				local gate = T.music and T.walk[1] or T.length - entry.fight
				local want = gate > 0 and entry.lead and math.max(0, entry.from - gate) or gate > 0 and entry.loop.Max - gate or entry.from - gate
				check(string.format("музыка босса идёт с начала показа: %.2f, надо %.2f", theme.TimePosition, want), theme.TimePosition > want - 0.3 and theme.TimePosition < want + 1) -- опоздавший клиент вступает позже по часам
				for _, s in ipairs(audio:GetChildren()) do
					check("вместе с темой босса не играет " .. s.Name, string.sub(s.Name, 1, 6) ~= "Music_" or s == theme or not s.IsPlaying)
				end
			end
			if short == "n" or short == "k" then
				local own = Bosses.timing(true, hall)
				local theme = game:GetService("SoundService").GameAudio:FindFirstChild("Music_" .. own.music)
				local entry, past = require("SoundBank").Music[own.music], clock - started
				if past >= 10 and not theme.IsLoaded then
					check("тема босса не играет, пока не скачалась", (theme.TimePosition or 0) == 0)
					check(string.format("загрузки ждёт один подписчик: %d", #theme.Loaded.handlers), #theme.Loaded.handlers == 1)
					local drums = game:GetService("SoundService").GameAudio:FindFirstChild("Music_Boss")
					check("пока темы нет, у боя играют барабаны", drums ~= nil or short == "n")
					theme.IsLoaded = true
					theme.Loaded:__fire()
					local want = entry.from + (short == "n" and past - own.walk[1] or entry.fight + past - 3)
					check(string.format("поздняя музыка начинается с верного места: %.2f, надо %.2f", theme.TimePosition, want), math.abs(theme.TimePosition - want) < 0.1)
				end
				if short == "k" and past >= 3 and last("State").run.intro then
					RS:FindFirstChild("TrialRemotes").Request.OnServerEvent:__fire(A, "skip")
				end
			end
			if slow and clock - started > 11 then
				slow.Parent = home
				slow = nil
			end
			runDue()
			RunService.Heartbeat:__fire(1 / 30)
			deliver()
			RunService.RenderStepped:__fire(1 / 30)
			RunService.PreSimulation:__fire(1 / 30)
		end
		if stump then
			local whole, n = nil, 0
			for _, m in ipairs(workspace.TrialBossFX:GetChildren()) do
				if m.Name == "BossPuppet" then
					whole, n = m, n + 1
				end
			end
			check("кость доехала: босс собран заново, один", n == 1 and whole ~= stump)
		end
		if short == "o" then
			check("герой появился: показ забрал камеру, кнопка «Пропустить» есть", A:GetAttribute("BossIntro") == true and pg.TrialBoss.Skip.Visible
				and workspace.CurrentCamera.CameraType == Enum.CameraType.Scriptable)
		end
		local sign, title = workspace.TrialBossFX:FindFirstChild("BossSign"), Bosses.timing(true, hall)
		if sign and short == "" and second > title.act[1] + title.title + 2 and second < title.act[2] - 0.6 then
			local n = 0
			for _, l in ipairs(sign:GetDescendants()) do
				n += l.ClassName == "ImageLabel" and l.Visible and l.ImageTransparency < 0.5 and 1 or 0
			end
			check("имя кистью видно, букв " .. n, n >= 3 and not pg.TrialBoss.Card.Visible)
		end
		local named = second - Bosses.timing(true, hall).name
		if short == "e" and named > 0.1 and named < 1.2 then -- карточка стоит на экране только эти секунды
			check("английская карточка: " .. pg.TrialBoss.Card.BossName.Text .. ", " .. pg.TrialBoss.Card.BossTitle.Text, pg.TrialBoss.Card.Visible and pg.TrialBoss.Card.BossName.Text == string.upper(Bosses.English[hall][1])
				and pg.TrialBoss.Card.BossTitle.Text == Bosses.English[hall][2] and pg.TrialBoss.Skip.Text == "Skip")
		end
		if short == "c" then -- камера стоит: за кадр до этого она была там же
			local was, act = workspace.CurrentCamera.CFrame, Bosses.timing(true, hall).act
			RunService.RenderStepped:__fire(1 / 30)
			clock += 1 / 30
			RunService.RenderStepped:__fire(1 / 30)
			check("спокойный показ: камера не едет", second < act[1] + 0.5 or second > act[2] - 0.5 or (workspace.CurrentCamera.CFrame.Position - was.Position).Magnitude < 0.001)
		end
		if second > Bosses.timing(short ~= "s", hall).length + 0.3 and short ~= "l" and short ~= "c" and short ~= "n" and short ~= "k" then
			for _, m in ipairs(c:GetChildren()) do
				local neck = m:GetAttribute("TrialMonster") and m:FindFirstChild("Head"):FindFirstChild("Head")
				for _, b in ipairs(neck and m:GetAttribute("Look") == "ogre" and m:GetDescendants() or {}) do -- подробного Стива ведут кости, а не суставы
					neck = b.ClassName == "Bone" and b.Transform and b.Transform ~= CFrame.identity and b or neck
				end
				check("в бою существо оживает: " .. m.Name, not m:GetAttribute("TrialMonster") or Bosses.byClips(m:GetAttribute("Look")) -- боссов с клипами ведёт BossLife, их проверяет tests/bossclips.py
					or neck.Transform and neck.Transform ~= CFrame.identity)
				table.remove(checks)
			end
		end
		if short == "" and hall == 2 then
			check("у могильщика ночь с первой секунды показа", require("LightDirector").current() == "ArenaNight")
			local lights = workspace.TrialBossFX:FindFirstChild("GraveLights", true)
			local boss = beasts()[1]
			local plain = not (boss and boss:FindFirstChild("HD")) -- запуск без «h»: подробной модели нет, фонаря тоже
			check("на выходе у могильщика фонарь", plain or second < 11 or second > Bosses.timing(true, 2).length or lights ~= nil)
			check("лёгкая графика не гасит фонарь", not lights or lights:FindFirstChildWhichIsA("PointLight", true):GetAttribute("KeepInLite"))
		elseif short == "" and hall == 3 and second < Bosses.timing(true, 3).length + 5 then -- дальше стоящий столбом герой может и погибнуть
			local own = Bosses.timing(true, 3)
			check("труппа выходит в темноте, до выдоха факира", require("LightDirector").current() == (second < own.walk[1] + 14 and "ArenaNight" or "Arena"))
		elseif short == "" and hall ~= 3 and last("State").run then -- run пуст: стоящий столбом герой погиб и уже внизу
			check("днём на арене светло", require("LightDirector").current() == "Arena")
		end
		if short == "w" then -- герой прижат к стене: ближняя сторона арены не закрывает бой
			local cam, at = workspace.CurrentCamera, c:GetAttribute("At")
			check("бой идёт, показ кончился", last("State").run.intro == nil and cam.CameraType == Enum.CameraType.Custom)
			local hero = at * Map.polar(30, 45.5) * CFrame.new(0, 3, 0)
			root.CFrame = hero
			local function look(back, up)
				cam.Focus = CFrame.new(hero.Position + Vector3.new(0, 3.5, 0))
				local out = (hero.Position - at.Position) * Vector3.new(1, 0, 1)
				cam.CFrame = CFrame.lookAt(cam.Focus.Position + out.Unit * back + Vector3.new(0, up, 0), cam.Focus.Position)
				RunService.RenderStepped:__fire(1 / 30)
				local eye, near, far, all = at:PointToObjectSpace(cam.CFrame.Position), 0, 0, 0
				local toward = Vector3.new(eye.X, 0, eye.Z).Unit
				for _, box in ipairs({ c, workspace.ArenaCrowd }) do
					for _, p in ipairs(box:GetDescendants()) do
						if p:IsA("BasePart") and p.Name ~= "Floor" then
							local v = at:PointToObjectSpace(p.Position) * Vector3.new(1, 0, 1)
							if v.Magnitude > 47 then
								all += 1
								local hidden = p.LocalTransparencyModifier == 1
								near += v.Unit:Dot(toward) > 0.99 and not hidden and 1 or 0
								far += v.Unit:Dot(toward) < 0.5 and hidden and 1 or 0
							end
						end
					end
				end
				return Vector3.new(eye.X, 0, eye.Z).Magnitude, near, far, all
			end
			local r, near, far, all = look(-20, 2)
			local rIn, nearIn = r, near
			check(string.format("камера над песком (%.0f): вся арена на месте, у стены рядом %d деталей", rIn, nearIn), rIn < 46 and nearIn > 5 and far == 0)
			r, near, far, all = look(26, 12)
			check(string.format("камера за стеной: до середины %.1f, ближних видно %d, дальних спрятано %d, всего %d", r, near, far, all),
				math.abs(r - Map.FLOOR - 8) < 0.1 and near == 0 and far == 0 and all > 100)
			do -- камера вдоль стены остаётся внутри: за стеной пустая земля
				local back, out = cam.CFrame, (hero.Position - at.Position) * Vector3.new(1, 0, 1)
				local side = out.Unit:Cross(Vector3.yAxis)
				cam.CFrame = CFrame.lookAt(cam.Focus.Position + side * 20 + Vector3.new(0, 6, 0), cam.Focus.Position)
				RunService.RenderStepped:__fire(1 / 30)
				local eye = at:PointToObjectSpace(cam.CFrame.Position) * Vector3.new(1, 0, 1)
				check(string.format("камера вдоль стены: до середины %.1f, до героя %.1f", eye.Magnitude, (cam.CFrame.Position - cam.Focus.Position).Magnitude),
					eye.Magnitude < 46.6 and (cam.CFrame.Position - cam.Focus.Position).Magnitude > 10)
				cam.CFrame = back
				RunService.RenderStepped:__fire(1 / 30)
			end
			do -- дальний город прячет ещё и слабая графика, а деталь может приехать уже у стены
				local View, near = require("ArenaWallView"), nil
				local toward = (hero.Position - at.Position) * Vector3.new(1, 0, 1)
				for _, p in ipairs(c:GetChildren()) do
					near = near or p:IsA("BasePart") and p.Name ~= "Floor" and p.LocalTransparencyModifier == 1 and p or nil
				end
				View.set(near, 0)
				local kept = near.LocalTransparencyModifier == 1
				View.set(near, 0.25)
				local new = Instance.new("Part")
				new.CFrame = CFrame.new(at.Position + toward.Unit * 50)
				new.LocalTransparencyModifier = 0 -- у заглушки сама не заполнена
				new.Parent = c
				c.DescendantAdded:__fire(new)
				RunService.RenderStepped:__fire(1 / 30)
				local gone = new.LocalTransparencyModifier == 1
				local back = cam.CFrame
				cam.CFrame = CFrame.new(at.Position + Vector3.new(0, 8, 0))
				RunService.RenderStepped:__fire(1 / 30)
				check(string.format("у стены: спрятанное не мигает, поздняя деталь тоже спрятана, потом всё возвращается (%s %s %s %s %s)", near.Name,
					tostring(kept), tostring(gone), tostring(near.LocalTransparencyModifier), tostring(new.LocalTransparencyModifier)),
					kept and gone and near.LocalTransparencyModifier == 0.25 and new.LocalTransparencyModifier == 0)
				View.set(near, 0)
				new:Destroy()
				cam.CFrame = back
				RunService.RenderStepped:__fire(1 / 30)
			end
			local big, tall = nil, nil -- высокий босс между камерой и героем полупрозрачен, а камера стоит дальше
			for _, m in ipairs(c:GetChildren()) do
				local body = m:GetAttribute("TrialMonster") and require("BossViewRules").Bodies[m:GetAttribute("Look")]
				if body then
					big, tall = m, body
				end
			end
			if big then
				local back, skin = cam.CFrame, big:FindFirstChildWhichIsA("BasePart", true)
				local gap = (big.PrimaryPart.Position - root.Position) * Vector3.new(1, 0, 1)
				local function at(way)
					for _ = 1, 15 do
						cam.CFrame = CFrame.lookAt(big.PrimaryPart.Position + gap.Unit * 9 * way + Vector3.new(0, 4, 0), cam.Focus.Position)
						step(0.1)
						RunService.RenderStepped:__fire(0.1)
					end
					return skin.LocalTransparencyModifier or 0
				end
				local over, least = at(1), A.CameraMinZoomDistance
				check(string.format("босс закрыл героя: прозрачен на %.2f, камера не ближе %s", over, tostring(least)), over > 0.6 and over < 0.8 and least == tall.back)
				cam.CFrame = CFrame.lookAt(root.Position - gap.Unit * 12 + Vector3.new(0, 6, 0), root.Position)
				for _ = 1, 15 do
					step(0.1)
					RunService.RenderStepped:__fire(0.1)
				end
				check("герой открыт: босс снова плотный " .. tostring(skin.LocalTransparencyModifier), (skin.LocalTransparencyModifier or 0) == 0)
				cam.CFrame = back
				RunService.RenderStepped:__fire(1 / 30)
			end
			for _, p in ipairs(workspace.ArenaCrowd:GetDescendants()) do
				if p:IsA("BasePart") and p.LocalTransparencyModifier == 1 then
					p.Transparency = 1
				end
			end
		end
		-- как видит игрок: спрятанные детали не рисуем
		for _, p in ipairs(c:GetDescendants()) do
			if p:IsA("BasePart") and p.LocalTransparencyModifier == 1 then
				p.Transparency = 1
			end
		end
		for _, p in ipairs(workspace.TrialBossFX:GetChildren()) do
			if p:IsA("BasePart") and p.Name == "Ring" and p.Transparency < 1 then
				p.Transparency = 0
			end
		end
		local maze = workspace.TrialBossFX:FindFirstChild("BossMaze")
		if hall == 8 and second > 5.4 and second < 10.5 and short == "" then
			check("минотавр: стены лабиринта на песке", maze ~= nil and #maze:GetChildren() > 50)
		elseif second > 11 or short == "s" then
			check("минотавр: стены ушли", maze == nil)
		end
		local things = workspace:FindFirstChild("YetiThings", true)
		local props = things and things:GetChildren() or {}
		table.move(maze and maze:GetChildren() or {}, 1, maze and #maze:GetChildren() or 0, #props + 1, props)
		for _, q in ipairs(props) do -- сводка ниже закончит показ и уберёт стены, верёвку и лунку: для кадра ставим такие же
			local p = Instance.new("Part")
			p.Size, p.CFrame, p.Color, p.Shape = q.Size, q.CFrame, q.Color, q.Shape
			p.Parent = workspace
		end
		for _, p in ipairs(body.HeroSword:GetDescendants()) do -- в Коридоре меч и посох спрятаны
			if p:IsA("BasePart") then
				p.Transparency = 1
			end
		end
		-- герой фигурой из трёх кубиков
		for _, q in ipairs({ { 0, 0, 2, 2, 1 }, { 0, 1.7, 1.2, 1.2, 1.2 }, { 0, -2, 1.8, 2, 0.9 } }) do
			local p = Instance.new("Part")
			p.Size = Vector3.new(q[3], q[4], q[5])
			p.CFrame = root.CFrame * CFrame.new(q[1], q[2], 0)
			p.Color = Color3.fromRGB(240, 205, 60)
			p.Parent = workspace
		end
		root.Transparency = 1
		local cam = workspace.CurrentCamera.CFrame
		if workspace.CurrentCamera.CameraType.Name == "Custom" then
			-- камера Roblox: направление сохраняет, расстояние до героя своё
			local head = root.Position + Vector3.new(0, 1.5, 0)
			cam = CFrame.lookAt(head - cam.LookVector * 12.5, head)
		end
		local look = cam.Position + cam.LookVector * 10
		print(string.format("-- spawn|%.2f,%.2f,%.2f|%.2f,%.2f,%.2f", cam.X, cam.Y, cam.Z, look.X, look.Y, look.Z))
		-- подробные модели: движение каждой кости от покоя, в мире (для render.py)
		for _, d in ipairs(workspace:GetDescendants()) do
			local name = d.ClassName == "MeshPart" and d:GetAttribute("Creep")
			if name and d.LocalTransparencyModifier ~= 1 then
				local Sh = require("CreepShapes")[name]
				local s = d.Size.Y / Sh.size[2]
				local toMesh = CFrame.new(-Sh.center[1] * s, -Sh.center[2] * s, -Sh.center[3] * s)
				local look = ({ Creep_Boar = "boar", Creep_Golem = "golem", Creep_Troll = "troll", Creep_Ogre = "ogre", Boss_Minotaur = "minotaur", Boss_Robot = "robot", Boss_City = "city", Boss_Gravedigger = "gravedigger", Boss_Paladin = "paladin", Boss_Yeti = "yeti", Boss_Fakir = "fakir", Boss_Juggler = "juggler", Boss_Drummer = "drummer" })[name] or "wolf"
				local joints = Bosses.joints(look, s)
				local beast = look == "wolf" or look == "boar"
				local sk
				if Bosses.byClips(look) then -- суставы клипов отмерены от пола
					joints = {}
					sk = { at = {}, up = {} }
					for n, r in pairs(require("BossClips").rest(look)) do
						sk.at[n], sk.up[n] = Vector3.new(r[2], r[3] - ({ robot = 5.6, minotaur = 8, city = 9, gravedigger = 5.5, paladin = 8, yeti = 5.6, fakir = 5, juggler = 3, drummer = 4 })[look], r[4]), r[1]
					end
				end
				if look == "ogre" then
					sk = { at = require("OgrePose").AT, up = require("OgrePose").UP }
				end
				sk = sk or beast and require("BeastPose").skeleton(look == "boar") or require("GiantPose").skeleton(look)
				for n, pivot in pairs(sk.at) do
					joints[n] = { parent = sk.up[n], pivot = pivot * s }
				end
				local out, bone, at = {}, {}, { [Bosses.byClips(look) and "" or "Body"] = d.CFrame * toMesh } -- у клипов своя кость может зваться Body
				for _, b in ipairs(d:GetDescendants()) do
					if b.ClassName == "Bone" then
						bone[b.Name] = b
					end
				end
				local function frame(n)
					if not at[n] then
						local r, pivot = bone[n].CFrame.Rotation, CFrame.new(joints[n].pivot)
						at[n] = frame(joints[n].parent) * pivot * r * (bone[n].Transform or CFrame.identity) * r:Inverse() * pivot:Inverse()
					end
					return at[n]
				end
				for n in pairs(joints) do
					frame(n)
				end
				at[""] = nil
				for n, cf in pairs(at) do
					local r = cf.r
					table.insert(out, string.format("%s %.4f %.4f %.4f " .. string.rep("%.5f ", 9), n, cf.X, cf.Y, cf.Z, r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9]))
				end
				print(string.format("-- creep|%s|%.4f|%s", name, s, table.concat(out, ";")))
				d.Transparency = 1
			end
		end
		local card, bar = pg.TrialBoss.Card, pg.TrialBoss.BossBar
		if second > Bosses.timing(true, hall).length + 1.8 then
			local up = hum.CameraOffset and hum.CameraOffset.Y or 0
			check("камера в бою поднята у великанов", math.abs(up - (last("State").run and Bosses.CameraLift[hall] or 0)) < 0.1)
		end
		if short ~= "d" and short ~= "m" then -- сводка без боя ниже закончила бы показ
			-- телефон 844×390: таймер и полоса целиком в верхней полоске Roblox и не ложатся друг на друга
			local low = Bosses.phoneTop(Vector2.new(844, 390), 58)
			check("телефон: таймер и полоса над боссом", low.timer >= -58 and low.timer + 28 <= low.bar and low.bar + 18 <= 0)
			check("телефон: полоса поставлена по-телефонному", bar.Size.Y.Offset == 18 and bar.Position.Y.Offset == Bosses.phoneTop(Vector2.new(844, 390), 0).bar)
			local box = pg.TrialUI.Stick
			check("Арена: «Выйти» под палец и внутри панели", box.Exit.Size.Y.Offset >= 44
				and box.Size.Y.Offset / 2 + box.Exit.Position.Y.Offset + box.Exit.Size.Y.Offset <= box.Size.Y.Offset)
			local arms, asked = pg.ArmouryUI, nil
			rawset(RS:FindFirstChild("TrialRemotes").Request, "FireServer", function(_, what, n)
				asked = what == "look" and n or asked
			end)
			State.OnClientEvent:__fire({ inside = true, weapon = 3, look = 0, weaponXp = 1234567, weaponNeed = 3000000 })
			check("круг оружия пишет урон: " .. box.Need.Text, box.Need.Text == "1 234 567 / 3 000 000" and box.WeaponLevel.Number.Text == "3")
			do -- палец держит кнопку: описание вместо нажатия, выход из Арены тоже не срабатывает
				local delay, wait = task.delay, nil
				local left = false
				rawset(RS:FindFirstChild("TrialRemotes").Request, "FireServer", function(_, what)
					left = left or what == "leave"
				end)
				for _, b in ipairs({ box.Armoury, box.Exit }) do
					task.delay = function(t, f, ...)
						wait = wait or f
					end
					b.AbsolutePosition, b.AbsoluteSize = Vector2.new(100, 20), Vector2.new(46, 46) -- заглушка место на экране не считает
					b.InputBegan:__fire({ UserInputType = Enum.UserInputType.Touch, UserInputState = Enum.UserInputState.Begin, Position = Vector3.zero })
					task.delay = delay
					wait()
					wait = nil
					local tip = pg:FindFirstChild("HintTip")
					local told = tip and tip.Tip.Visible and tip.Tip.Title.Text
					b.Activated:__fire()
					check("удержание кнопки показывает описание: " .. tostring(told), told == (b == box.Exit and "Выйти с Арены" or "Оружейная") and not arms.Enabled and not left)
				end
				require("HintTip").hide()
				box.Exit.Activated:__fire()
				check("обычное касание выводит с Арены", left)
				rawset(RS:FindFirstChild("TrialRemotes").Request, "FireServer", function(_, what, n)
					asked = what == "look" and n or asked
				end)
			end
			box.Armoury.Activated:__fire()
			check("оружейная открывается кнопкой", arms.Enabled)
			arms.Window.Weapon_4.Activated:__fire()
			check("закрытое не выбирается", asked == nil and string.find(arms.Window.Weapon_4.WeaponName.Text, "уровне 4") ~= nil)
			arms.Window.Weapon_2.Activated:__fire()
			check("открытое выбирается", asked == 2)
			if last("State").run then -- бой вдвоём: урон группы, гибель товарища видна, итог прошлого боя убран
				local run = table.clone(last("State").run)
				run.damage, run.group = 25, { { id = A.UserId, name = "Аня", alive = true }, { id = 7, name = "Боря", alive = true } }
				local ui = pg.TrialUI
				State.OnClientEvent:__fire({ inside = true, weapon = 5, damage = 45, result = { win = false, text = "Герой пал" } })
				check("Арена: итог боя ниже кнопок панели", ui.Result.Visible and ui.Result.Position.Y.Offset - ui.Result.Size.Y.Offset / 2 >= box.Position.Y.Offset + box.Size.Y.Offset)
				State.OnClientEvent:__fire({ inside = true, weapon = 5, damage = 45, run = run })
				check("новый бой: прошлый итог убран, урон группы: " .. box.Sub.Text, not ui.Result.Visible and box.Sub.Text == "Урон 25 · В строю 2 из 2")
				run = table.clone(run)
				run.group = { run.group[1], { id = 7, name = "Боря", alive = false } }
				local delay, held, wait = task.delay, nil, nil
				task.delay = function(t, f, ...)
					if string.find(ui.Tip.Text, "выбывает") and not held then
						wait, held = t, f
						return
					end
					return delay(t, f, ...)
				end
				State.OnClientEvent:__fire({ inside = true, weapon = 5, damage = 45, run = run })
				task.delay = delay
				check("товарищ пал: " .. ui.Tip.Text, ui.Tip.Visible and ui.Tip.Text == "Боря выбывает из боя" and box.Sub.Text == "Урон 25 · В строю 1 из 2")
				held()
				-- пока босс выходит, подсказки боя ещё нет и возвращать нечего
				check("недочитанная подсказка вернулась через " .. tostring(wait) .. ": " .. ui.Tip.Text, run.intro and wait == 5 or wait == 2.5 and ui.Tip.Visible and string.find(ui.Tip.Text, run.tip, 1, true) == 1)
			end
			State.OnClientEvent:__fire(last("State"))
			check("в бою оружейная закрыта", not last("State").run or not arms.Enabled and not box.Armoury.Visible)
			rawset(RS:FindFirstChild("TrialRemotes").Request, "FireServer", nil)
			check("компьютер: раскладка обычная", Bosses.phoneTop(Vector2.new(1280, 720), 58) == nil)
		end
		if short == "s" then
			check("короткий выход: камера смотрит на ворота", workspace.CurrentCamera.CFrame.LookVector.Z > 0.7)
		elseif short == "d" or short == "m" then
			check("показ прячет окна", pg.HeroCombat.Enabled == false and pg.Stats.Enabled == false)
			if short == "d" then
				hum.Health = 0
				hum.Died:__fire()
				check("погиб во время показа: камера свободна сразу", A:GetAttribute("BossIntro") == nil and not pg.TrialBoss.Skip.Visible)
				deliver()
				check("погиб во время показа: ворота закрыты и на вид", (function()
					for _, m in ipairs(c:GetChildren()) do
						if m.Name == "GateLeaf" and math.abs(m.Wood.Position.X) > 6 then
							return false
						end
					end
					return true
				end)())
				check("после показа окна вернулись", pg.HeroCombat.Enabled and pg.Stats.Enabled)
			else
				A:SetAttribute("MatchSide", 1)
				deliver()
				check("матч во время показа: окно героя вернулось, открытое игроком закрыто", pg.HeroCombat.Enabled and not pg.Stats.Enabled)
				check("в матче окон Арены нет", not pg.TrialUI.Enabled)
				local asked, req = 0, RS:FindFirstChild("TrialRemotes").Request
				rawset(req, "FireServer", function(_, what)
					asked += what == "state" and 1 or 0
				end)
				State.OnClientEvent:__fire({ inside = false })
				A:SetAttribute("InTrials", nil)
				clock += 2
				runDue()
				local calm = asked
				A:SetAttribute("InTrials", true) -- вошёл, а сводка потерялась: окно просит её снова
				clock += 2
				runDue()
				A:SetAttribute("InTrials", nil)
				check(string.format("сводка не дошла: просим ещё раз (%d, без нужды %d)", asked, calm), calm == 0 and asked == 1)
				rawset(req, "FireServer", nil)
				check("матч во время показа: камера свободна", workspace.CurrentCamera.CameraType == Enum.CameraType.Custom and A:GetAttribute("BossIntro") == nil)
			end
		end
		if hall == 2 and short == "" and second > Bosses.timing(true, 2).length + 1.8 then -- бой с могильщиком: скелеты, гибель, победа, свет
			local bossModel = beasts()[1]
			local bossHum = bossModel:FindFirstChildOfClass("Humanoid")
			local CS = game:GetService("CollectionService")
			local function servants()
				local n = 0
				for _, m in ipairs(arena() and arena():GetChildren() or {}) do
					n += m.Name == "Skeleton" and CS:HasTag(m, "BoneServant") and 1 or 0
				end
				return n
			end
			hum.MaxHealth, hum.Health = 1e6, 1e6
			step(2)
			check("скелетов ещё нет", servants() == 0)
			bossHum.Health = bossHum.MaxHealth * 0.45
			for _ = 1, 12 do
				step(1)
				if servants() > 0 then
					break
				end
			end
			local n = servants()
			check("на половине здоровья встали скелеты: " .. n, n == 2 and #beasts() == 1)
			deliver()
			check("в бою ночь", require("LightDirector").current() == "ArenaNight")
			check("свой бой известен: " .. tostring(A:GetAttribute("ArenaFight")), arena() and A:GetAttribute("ArenaFight") == arena().Name)
			do -- герой в темноте подсвечен, в яме ещё и обведён
				local body = A.Character
				local function frames(n)
					for _ = 1, n do
						RunService.RenderStepped:__fire(1 / 30)
					end
				end
				A:SetAttribute("PitUntil", nil)
				frames(30)
				local spot = body.HumanoidRootPart:FindFirstChild("NightHero")
				local light = spot and spot:FindFirstChildOfClass("PointLight")
				check("герой в темноте подсвечен", light and light:GetAttribute("KeepInLite") and light.Brightness > 1 and light.Range < 12 and not body:FindFirstChild("NightHeroLine"))
				local before = light.Brightness
				A:SetAttribute("PitUntil", workspace:GetServerTimeNow() + 1e3)
				frames(1)
				check("в яме герой ярче и обведён", light.Brightness > before and body:FindFirstChild("NightHeroLine"))
				A:SetAttribute("PitUntil", nil)
				frames(1)
				check("вылез из ямы: контура нет", not body:FindFirstChild("NightHeroLine"))
			end
			bossHum.Health = 0
			bossHum.Died:__fire()
			for _, m in ipairs(arena():GetChildren()) do -- заглушка сама Died при нулевом здоровье не шлёт
				local h = m.Name == "Skeleton" and m:FindFirstChildOfClass("Humanoid")
				if h then
					check("у скелета не осталось здоровья", h.Health <= 0)
					h.Died:__fire()
				end
			end
			step(1)
			deliver()
			check("победа, когда пал могильщик", last("State").result and last("State").result.win)
			for _ = 1, 20 do
				step(1)
				deliver()
				RunService.RenderStepped:__fire(1 / 30)
			end
			check("после боя светло: " .. require("LightDirector").current(), require("LightDirector").current() == "Hypogeum" and A:GetAttribute("ArenaDark") == nil and A:GetAttribute("ArenaFight") == nil)
			check("после боя подсветки героя нет", not A.Character.HumanoidRootPart:FindFirstChild("NightHero"))
		end
		do -- экран повернули: полоса встаёт заново, без нового показа
			workspace.CurrentCamera.ViewportSize = Vector2.new(1280, 720)
			pg.TrialBoss.AbsoluteSize = Vector2.new(1280, 720)
			check("поворот экрана: полоса пересчитана", bar.Size.Y.Offset == 24 and bar.Position.Y.Offset == 114)
		end
		print("-- fov|" .. workspace.CurrentCamera.FieldOfView)
		print(string.format("-- ui|%s|%s|%s|%s|%.2f", tostring(card.Visible), card.BossName.Text, card.BossTitle.Text, tostring(bar.Visible), bar.Fill.Size.X.Scale))
	else
		-- Манекен: удары растят силу палки, слишком частые не засчитываются
		local dummy -- свой манекен: на месте написан его хозяин
		for _, m in ipairs(c:GetChildren()) do
			if m.Name == "Spot" and m:GetAttribute("Owner") == A.UserId then
				dummy = m:FindFirstChild("Манекен бойца")
				check("кнопка стойки есть и выключена, пока её не включит клиент хозяина", m.RackBoard:FindFirstChild("WeaponRack").Enabled == false)
			end
		end
		check("манекен на месте, рядом с первой аркой", dummy ~= nil and (dummy.PrimaryPart.Position - (CFrame.new(0, 40, 1500) * Map.before(1)).Position).Magnitude < 24)
		do -- вошёл у портала и смотрит на первую арку
			local to = (CFrame.new(0, 40, 1500) * Map.at(1, Map.RING_IN)).Position - root.Position
			check("герой входит у портала, лицом к первой арке", (root.Position - (CFrame.new(0, 43.5, 1500) * Map.SPAWN).Position).Magnitude < 6
				and Vector3.new(to.X, 0, to.Z).Unit:Dot(root.CFrame.LookVector) > 0.99)
		end
		do -- дорожка к цели не проходит сквозь стены, колонны и манекены
			local solid, bumps, worst = {}, 0, ""
			for _, d in ipairs(c:GetDescendants()) do
				if d:IsA("BasePart") and d.CanCollide and d.Name ~= "Floor" and d.Name ~= "Ceiling" and d.Position.Y - d.Size.Y / 2 < 45 then
					table.insert(solid, d)
				end
			end
			local ends = { Map.SPAWN.Position, Map.before(6).Position }
			for _, spot in ipairs(Map.Spots) do
				table.insert(ends, (spot * CFrame.new(0, 0, -15)).Position)
			end
			for hall = 1, Map.CELLS do
				table.insert(ends, Map.pad(hall).Position)
			end
			for i, from in ipairs(ends) do
				for k, to in ipairs(ends) do
					local points = Map.path(from, to)
					for n = 1, #points - 1 do
						local len = (points[n + 1] - points[n]).Magnitude
						for s = 0, len, 1 do
							local at = CFrame.new(0, 43, 1500) * (points[n] + (points[n + 1] - points[n]) * (s / math.max(len, 0.01)))
							for _, d in ipairs(solid) do
								local p = d.CFrame:PointToObjectSpace(at)
								if math.abs(p.X) < d.Size.X / 2 + 1.3 and math.abs(p.Y) < d.Size.Y / 2 and math.abs(p.Z) < d.Size.Z / 2 + 1.3 then
									bumps += 1
									worst = string.format("%d-%d %s %.0f,%.0f", i, k, d.Name, at.X, at.Z - 1500)
								end
							end
						end
					end
				end
			end
			check("дорожка к цели нигде не упирается (" .. bumps .. " " .. worst .. ")", bumps == 0)
		end
		faceTo(dummy, 4)
		clock += 1
		Attack:__fire(A, "light", { dummy }, {})
		local function xp()
			return last("State").weaponXp
		end
		local function trialXp()
			step(0.6)
			return xp()
		end
		step(0.6)
		check("удар по манекену засчитан уроном: " .. xp(), xp() >= 10 and xp() == last("Hit").amount)
		local one = xp()
		Attack:__fire(A, "light", { dummy }, {})
		Attack:__fire(A, "light", { dummy }, {})
		step(0.6)
		check("два удара подряд без паузы засчитаны как один", xp() >= 2 * one and xp() <= 5 * one)
		do -- профиль новее сервера: манекен не растит оружие (отчёт dot 334)
			local Schema = require("ProfileSchema")
			local was, before = Schema.VERSION, trialXp()
			Schema.VERSION = 0
			clock += 1
			Attack:__fire(A, "light", { dummy }, {})
			check("старый сервер: удар по манекену ничего не меняет", trialXp() == before
				and last("Hit", function(d) return d.note and string.find(d.note, "зайдите в игру заново") ~= nil end) ~= nil)
			Schema.VERSION = was
		end
		do
			local before = trialXp()
			Attack:__fire(A, "heavy", { dummy }, {})
			check("«Сильного удара» больше нет: сервер его не принимает", trialXp() == before)
			hum.MaxHealth, hum.Health = 100, 40
			local share = hum.Health / hum.MaxHealth
			RS:FindFirstChild("HeroRemotes").ChooseClass.OnServerEvent:__fire(A, "rogue")
			check("смена класса на Арене не лечит", A:GetAttribute("HeroClass") == "rogue" and math.abs(hum.Health / hum.MaxHealth - share) < 0.02)
			RS:FindFirstChild("HeroRemotes").ChooseClass.OnServerEvent:__fire(A, "mage")
			check("посоха на Арене нет", Heroes.weapon(A) == nil)
			hum.Health = hum.MaxHealth
		end
		for _ = 1, Rules.weaponNeed(1) / Rules.weaponDamage(1) do
			clock += 0.5
			Attack:__fire(A, "light", { dummy }, {})
		end
		step(0.6)
		check("оружие выросло до 2 уровня", last("State").weapon == 2 and last("State").damage == Rules.weaponDamage(2))
		check("новое оружие в руке", body:FindFirstChild("TrialStick"):GetAttribute("Level") == 2)
		do -- оружейная: вид меняется, урон нет, закрытое не взять
			Request:__fire(A, "look", 1)
			check("в руке вид первого уровня, урон второго", body:FindFirstChild("TrialStick"):GetAttribute("Level") == 1 and last("State").look == 1 and last("State").damage == Rules.weaponDamage(2))
			for _, bad in ipairs({ 3, -1, 0.5, "2", {} }) do
				Request:__fire(A, "look", bad)
			end
			check("закрытый вид не взять", last("State").look == 1)
			Request:__fire(A, "look", 0)
			check("снова вид своего уровня", body:FindFirstChild("TrialStick"):GetAttribute("Level") == 2)
			check("полоска: урон и сколько нужно", last("State").weaponNeed == 17000 and last("State").weaponXp < 17000)
		end
		do -- стойка за манекеном: имя, раса, своё оружие цветное, остальное тёмное
			local rack = dummy.Parent.Rack:GetChildren()
			if RACE == "hd" then -- сетки оружия приехали позже остальных: простое на стойках сменилось
				local AW, fake = require("ArenaWeapons"), Instance.new("Part")
				check("пока сеток оружия нет, на стойке простое", dummy.Parent.Rack:FindFirstChild("ArmSpare") ~= nil)
				for i = 1, 10 do
					AW.publish(i, fake, 0, nil)
				end
				step(1.2)
				local spare = 0
				for _, d in ipairs(c:GetDescendants()) do
					spare += d.Name == "ArmSpare" and 1 or 0
				end
				check("сетки оружия приехали: простых не осталось (" .. spare .. ")", spare == 0)
				rack = dummy.Parent.Rack:GetChildren()
			end
			check("на стойке десять видов оружия, на табличке имя", #rack == (RACE == "hd" and 11 or 20) and string.find(dummy.Parent.Plate.Sign.Text.Text, "Аня") ~= nil)
		end
		check("при росте надпись над манекеном", last("Hit", function(d) return d.note and string.find(d.note, "Новое оружие") ~= nil end) ~= nil)

		-- Закрытая арка не пускает
		onPad(2)
		check("2 арка закрыта, пока не пройдена 1", last("State").pad.refused == "locked" and #last("State").pad.members == 0)
		Request:__fire(A, "start")
		step(5)
		check("с закрытой платформы не уехать", last("State").run == nil)
		do -- профиль из более новой версии игры: на старом сервере бой не начать (отчёт dot 310)
			local Schema = require("ProfileSchema")
			local was = Schema.VERSION
			Schema.VERSION = 0
			onPad(1)
			check("старый сервер: об этом знает и строка цели", last("State").outdated == true)
			check("старый сервер: просим перезайти", last("State").pad.refused == "outdated" and #last("State").pad.members == 0)
			Request:__fire(A, "start")
			step(5)
			check("старый сервер: бой не начался", last("State").run == nil)
			Schema.VERSION = was
			onPad(2)
		end

		-- Арка 1: волк, победа
		onPad(1)
		check("на платформе: старший, места, вход для всех", (function()
			local p = last("State").pad
			return p.hall == 1 and #p.members == 1 and p.members[1].id == 101 and p.size == Arena.MAX and p.friends == false and p.startAt == nil
		end)())
		Request:__fire(A, "pad", 2, true)
		check("старший выбрал двоих и друзей", last("State").pad.size == 2 and last("State").pad.friends == true)
		Request:__fire(A, "start")
		check("пошёл отсчёт", math.abs(last("State").pad.startAt - clock - Arena.COUNTDOWN) < 0.01)
		Request:__fire(A, "cancel")
		check("отмена", last("State").pad.startAt == nil)
		hum.Health = hum.MaxHealth * 0.4 -- раны прошлого боя
		go(1)
		check("бой начинается с полным здоровьем", hum.Health == hum.MaxHealth)
		local run = last("State").run
		check("бой начат: босс 1, таймер " .. Rules.Levels[1].time .. " с", run ~= nil and run.level == 1 and run.endsAt > 0)
		do -- музыка, сценка и бой каждого босса сходятся по времени: доли — в TrialBosses.Own, дорожки — в SoundBank
			local Bank = require("SoundBank")
			for level, def in ipairs(Rules.Levels) do
				if def.soon then -- босса ещё делают
					continue
				end
				local T, name = Bosses.Own[level], "показ " .. level .. ": "
				check(name .. "есть своё время", T ~= nil)
				local theme = Bank.Music[T.music]
				check(name .. "есть своя музыка с кругом для боя", theme and theme.id > 0 and theme.loop)
				check(name .. "музыка боя вступает ровно в конце показа", math.abs(theme.fight - (T.length - T.walk[1])) < 0.01)
				check(name .. "круг — после начала боя и не короче 20 секунд", theme.loop.Min > theme.from + theme.fight and theme.loop.Max > theme.loop.Min + 20)
				check(name .. "и сценка, и крупный план дольше трёх секунд", T.film or T.walk[2] == T.act[1]
					and T.title >= 3 and T.act[1] + T.title < T.act[2] - 3)
				if T.circus then -- имя труппы вверху кадра: полоса здоровья ждёт, пока оно уйдёт
					local sign = require("BossActs").Looks.fakir.sign
					check(name .. "полоса здоровья не поверх имени", T.act[1] + sign.out + 0.22 <= T.bar[1] + 0.02 and T.bar[2] <= T.length + 0.001)
				end
				check(name .. "рёв после сценки и до конца показа", (T.circus or T.act[2] < T.roar[1]) and (T.roar[2] <= T.length + 0.001 or T.roar[1] > T.length)) -- факир выдыхает огонь, и из него загорается имя; за концом показа — босс без рёва
				for _, at in ipairs(T.steps) do
					check(name .. "удары ногой между сценкой и рёвом", at - 0.4 >= T.act[2] - 0.2 and at < T.roar[1] + 0.1)
				end
			end
		end
		check("первая встреча: полный выход босса", run.intro and run.intro.full == true and clock - run.intro.startAt < 0.25)
		check("таймер ждёт конца выхода", math.abs(run.endsAt - run.intro.startAt - Bosses.timing(true, 1).length - Rules.Levels[1].time) < 0.01)
		c = arena()
		do
			local n = 0
			for _, d in ipairs(c:GetDescendants()) do
				n += d:IsA("BasePart") and 1 or 0
			end
			check("на арене не больше 520 деталей (" .. n .. ")", n <= (RACE == "hd" and 900 or 520))
		end
		check("герой на подъёмнике, лицом к воротам", (root.Position - (c:GetAttribute("At") * CFrame.new(Map.LIFT)).Position).Magnitude < 5 and root.CFrame.LookVector.Z > 0.99)
		for _, leaf in ipairs(c:GetChildren()) do
			check("ворота на сервере закрыты", leaf.Name ~= "GateLeaf" or leaf.Wood.CanCollide)
			table.remove(checks)
		end
		local wolf = beasts()[1]
		check("на арене волк", wolf ~= nil and wolf:FindFirstChildOfClass("Humanoid").MaxHealth == Rules.packHp(1)[1])
		local hpBefore = hum.Health
		faceTo(wolf, 3)
		clock += 1
		Attack:__fire(A, "light", { wolf }, {})
		step(Bosses.timing(true, 1).length - 1.7)
		check("во время выхода волк не кусает и не получает урона", hum.Health == hpBefore and wolf:GetAttribute("Waking") == 1
			and wolf:FindFirstChildOfClass("Humanoid").Health == Rules.packHp(1)[1] and wolf.PrimaryPart.Anchored == true)
		step(0.7)
		check("выход закончился: бой идёт, время полное", last("State").run.intro == nil and wolf:GetAttribute("Waking") == nil
			and wolf.PrimaryPart.Anchored == false and math.abs(last("State").run.endsAt - clock - Rules.Levels[1].time) < 0.5)
		do -- физики здесь нет, поэтому роняем волка сами: опора обязана вернуть его на песок в том же кадре
			local r = wolf.PrimaryPart
			local stand = wolf:GetAttribute("FloorY") + wolf:GetAttribute("RootHeight")
			local hold = r:FindFirstChildOfClass("AlignPosition")
			r.AssemblyLinearVelocity = Vector3.new(3, -20, 0)
			r.CFrame += Vector3.new(0, stand - 2 - r.Position.Y, 0)
			RunService.Heartbeat:__fire(1 / 60)
			check("существо в начале боя не уходит под песок", math.abs(r.Position.Y - stand) < 0.01 and r.AssemblyLinearVelocity.Y == 0
				and hold and hold.Enabled and hold.Position.Y == stand)
		end
		step(3) -- волк кусает героя
		check("клиент видит замах и укус волка", wolf:GetAttribute("Move") == "melee" and wolf:GetAttribute("StrikeAt") ~= nil and wolf:GetAttribute("FloorY") ~= nil)
		check("волк кусает героя (" .. hpBefore .. " -> " .. hum.Health .. ")", hum.Health < hpBefore)
		do -- сервер ещё видит героя спиной к волку: удар с разворота проходит, если взгляд пришёл с ударом
			local whp = wolf:FindFirstChildOfClass("Humanoid")
			clock += 1
			faceTo(wolf, 3)
			root.CFrame = root.CFrame * CFrame.Angles(0, math.pi, 0)
			local back, was = root.CFrame.LookVector, whp.Health
			Attack:__fire(A, "light", { wolf }, {})
			local blind = whp.Health == was
			clock += 1
			Attack:__fire(A, "light", { wolf }, { look = { -back.X, -back.Z } })
			check("удар с разворота проходит, спиной без взгляда нет", blind and whp.Health < was)
		end
		local swings = 0
		while wolf:FindFirstChildOfClass("Humanoid").Health > 0 and swings < 200 do
			clock += 0.5
			faceTo(wolf, 3)
			Attack:__fire(A, "light", { wolf }, {})
			swings += 1
		end
		check("клиент видит гибель волка", wolf:GetAttribute("DieAt") ~= nil and wolf:GetAttribute("HurtAt") ~= nil)
		check("волк убит за " .. swings .. " ударов", wolf:FindFirstChildOfClass("Humanoid").Health <= 0)
		step(0.3)
		local res = last("State", function(d) return d.result end)
		check("победа: " .. string.gsub(res and res.result.text or "", "\n", " / "), res and res.result.win)
		check("за победу открыт облик", res and string.find(res.result.text, "Открыт облик") ~= nil)
		check("открыта 2 арка", last("State").reached == 2 and last("State").seals == Rules.Levels[1].seals)
		check("таймер убран, герой ещё на арене под крики", last("State").run == nil and last("State").arena ~= nil)
		step(5.2)
		check("после победы герой у своей арки", last("State").arena == nil and (root.Position - (CFrame.new(0, 43.5, 1500) * Map.before(1)).Position).Magnitude < 6)

		do -- метки ударов: полоса кабана лежит весь разбег, волк не кусает того, на кого не замахивался
			local M = require("Monsters")
			local hits = {}
			local api = { damageHero = function(p) table.insert(hits, p) end, broadcast = function() end }
			local function hero(name, x)
				return { player = name, root = { Position = Vector3.new(x, 113, 1500), AssemblyLinearVelocity = Vector3.zero } }
			end
			local function beast(kind)
				hits = {}
				local m = M.spawn(kind, Vector3.new(0, 110, 1500), 110, workspace, {}, 0, 100)
				m.nextAttack, m.asleep = 0, false
				return m
			end
			local boar = beast("Boar")
			local t = os.clock() + 5
			M.think(boar, t, { hero("a", 6) }, api)
			local drawn = boar.telegraph ~= nil and boar.windupUntil ~= nil
			t = boar.windupUntil + 0.01
			M.think(boar, t, { hero("a", 6) }, api)
			local kept = boar.dashUntil ~= nil and boar.telegraph ~= nil
			M.think(boar, boar.dashUntil + 0.2, { hero("a", 60) }, api)
			do -- герой стоит в полосе: урон приходит при касании, отбрасывает вперёд по ходу разбега
				local worst, back = 0, 0
				for far = 6, 17, 1.5 do
					local b = beast("Boar")
					local at, gap = os.clock() + 5, nil
					local one = { hero("a", far) }
					local was = 0 -- где кабан был шаг назад: там его видит игрок
					local reply = { broadcast = function() end, damageHero = function(_, _, _, from)
						gap = far - 3 - was
						back += (one[1].root.Position - from):Dot(b.dashDir) <= 0 and 1 or 0
						return "hit"
					end }
					M.think(b, at, one, reply)
					at = b.windupUntil + 0.01
					M.think(b, at, one, reply)
					local ran = 0
					for _ = 1, 7 do
						at += 0.1
						was = ran
						if at <= b.dashUntil + 0.001 then
							ran += 5.5
							b.root.CFrame = b.root.CFrame + b.dashDir * 5.5
						end
						M.think(b, at, one, reply)
						if not b.dashUntil then
							break
						end
					end
					worst = math.max(worst, gap or 99)
					M.destroy(b)
				end
				check(string.format("кабан: урон при касании (до морды не больше %.1f), отбрасывает вперёд", worst), worst < 1 and back == 0)
			end
			do -- против группы: у голема растёт темп, но не урон, у остальных и то и другое
				local four = require("ArenaRules").bossScale(4)
				local function grown(kind)
					local b = beast(kind)
					local was = b.spec
					M.scale(b, four)
					M.destroy(b)
					return b.spec.damage / was.damage, b.spec.cooldown / was.cooldown
				end
				local gd, gt = grown("Golem")
				local wd = grown("Wolf")
				check("группа: удар голема не крепнет, у волка крепнет", gd == 1 and gt < 1 and math.abs(wd - four.damage) < 1e-9)
			end
			do -- вылетел за край на разбеге: задетый у самого края получает урон, потом кабан возвращается домой
				local b = beast("Boar")
				local at, count, side = os.clock() + 5, 0, 0
				local start = b.root.Position
				local edge = { { player = "a", root = { Position = Vector3.new(13, 113, 1502), AssemblyLinearVelocity = Vector3.zero } } }
				local reply = { broadcast = function() end, damageHero = function(_, _, _, from)
					count += 1
					local d = edge[1].root.Position - from
					side = math.abs(d.X * b.dashDir.Z - d.Z * b.dashDir.X)
					return "hit"
				end }
				M.think(b, at, { hero("a", 13) }, reply)
				b.home, b.center, b.leash = start, start, 4
				at = b.windupUntil + 0.01
				M.think(b, at, edge, reply)
				for _ = 1, 2 do
					at += 0.1
					b.root.CFrame = b.root.CFrame + b.dashDir * 5.5
					M.think(b, at, edge, reply)
				end
				local stopped = b.shove == nil
				for _ = 1, 4 do
					at += 0.1
					M.think(b, at, edge, reply)
				end
				check("кабан у края Арены: задел один раз, отбросил ровно вперёд, вернулся домой",
					count == 1 and side < 0.01 and stopped and b.dashUntil == nil and ((b.root.Position - start) * Vector3.new(1, 0, 1)).Magnitude < 0.1)
				M.destroy(b)
			end
			do -- увернулся на разбеге: кабан оглушён надолго, как при промахе
				local function dash(answer)
					local b = beast("Boar")
					local at = os.clock() + 5
					local reply = { damageHero = function() return answer end, broadcast = function() end }
					M.think(b, at, { hero("a", 6) }, reply)
					at = b.windupUntil + 0.01
					M.think(b, at, { hero("a", 6) }, reply)
					b.root.CFrame = b.root.CFrame + b.dashDir * 8
					M.think(b, at + 0.1, { hero("a", 6) }, reply)
					M.think(b, at + 0.2, { hero("a", 6) }, reply)
					local touched = next(b.dashHit) ~= nil
					at = b.dashUntil + 0.2 -- разбег кончается позже на HeroCombat.DASH_SEEN
					M.think(b, at, { hero("a", 6) }, reply)
					local long = b.stunUntil - at
					M.destroy(b)
					return touched and long or -1
				end
				local miss, hit = dash("dodged"), dash("hit")
				check(string.format("увернулся от кабана: оглушён %.1f с, попал: %.1f с", miss, hit), hit > 0 and miss > hit * 2)
			end
			check("полоса кабана лежит до конца разбега", drawn and kept and boar.dashUntil == nil and boar.telegraph == nil)
			M.destroy(boar)
			do -- очередь стаи: попадания по одному герою не ближе полсекунды, разным героям очередь не мешает
				local pack = {}
				for i = 1, 4 do
					hits = {}
					local m = M.spawn(i <= 2 and "WolfLeader" or "Wolf", Vector3.new(i, 110, 1500), 110, workspace, pack, 0, 1000)
					m.nextAttack, m.asleep, m.spread, m.arcUntil = 0, false, 0.5, 0
					table.insert(pack, m)
				end
				local at, now, one = {}, os.clock() + 5, { hero("a", 2) }
				local count = { damageHero = function() table.insert(at, now) end, broadcast = function() end }
				for _ = 1, 300 do
					now += 0.1
					for _, m in ipairs(pack) do
						M.think(m, now, one, count)
					end
				end
				local gap = math.huge
				local least, most = math.huge, 0 -- никто не остаётся без укусов
				for _, m in ipairs(pack) do
					least, most = math.min(least, m.attacks), math.max(most, m.attacks)
				end
				for i = 2, #at do
					gap = math.min(gap, at[i] - at[i - 1])
				end
				check(string.format("стая бьёт по очереди: %d ударов за 30 с, ближайшие через %.1f с, у каждого %d–%d", #at, gap, least, most), #at >= 20 and gap > 0.39 and least * 2 >= most)
				-- то же за героем, который бегает кругами: звери идут туда, куда их послали, со своей скоростью
				local start, runner = now + 10, hero("a", 0)
				now = start
				for i, m in ipairs(pack) do
					m.attacks, m.nextAttack, m.queued, m.windupUntil = 0, now, nil, nil
					m.flank, m.center, m.leash = (i - 1) * math.rad(70) * (i % 2 == 0 and 1 or -1), Vector3.new(0, 110, 1500), 45
					m.root.CFrame = CFrame.new(i * 4 - 10, m.root.Position.Y, 1512)
					rawset(m.hum, "MoveTo", function(_, p) m.goalTest = p end)
				end
				for k = 1, 500 do
					now = start + k * 0.1
					local a = k * 0.1 * 16 / 18
					runner.root.Position = Vector3.new(18 * math.cos(a), 113, 1500 + 18 * math.sin(a))
					runner.root.AssemblyLinearVelocity = Vector3.new(-math.sin(a), 0, math.cos(a)) * 16
					for _, m in ipairs(pack) do
						M.think(m, now, { runner }, count)
						local p = m.root.Position
						local d = m.goalTest and Vector3.new(m.goalTest.X - p.X, 0, m.goalTest.Z - p.Z) or Vector3.zero
						if d.Magnitude > 0.1 then
							m.root.CFrame = m.root.CFrame + d.Unit * math.min(d.Magnitude, m.hum.WalkSpeed * 0.1)
						end
					end
				end
				local each = {}
				least, most = math.huge, 0
				for _, m in ipairs(pack) do
					table.insert(each, m.attacks)
					least, most = math.min(least, m.attacks), math.max(most, m.attacks)
				end
				check("за бегущим героем кусают все: " .. table.concat(each, ", "), least * 2 >= most)
				local x, y = pack[1], pack[2]
				for _, m in ipairs(pack) do
					m.windupUntil, m.nextAttack, m.retreatUntil, m.stunUntil, m.queued = nil, 0, 0, 0, nil
					m.root.CFrame = CFrame.new(1, m.root.Position.Y, 1500)
				end
				now += 10
				x.target, y.target = "a", "b"
				M.think(x, now, { hero("a", 1), hero("b", 2) }, count)
				M.think(y, now, { hero("a", 1), hero("b", 2) }, count)
				check("разных героев кусают одновременно", x.windupUntil ~= nil and y.windupUntil ~= nil)
				local z = pack[3]
				z.target = "a"
				M.think(z, now, { hero("a", 1), hero("b", 2) }, count)
				local waited = z.windupUntil == nil and z.nextAttack > now
				do -- круг голема заденет и чужого героя: волк того героя ждёт; кто вне круга, того кусают сразу
					local team = {}
					local g = M.spawn("Golem", Vector3.new(0, 110, 1500), 110, workspace, team, 0, 1000)
					local w = M.spawn("Wolf", Vector3.new(3, 110, 1500), 110, workspace, team, 0, 1000)
					for _, m in ipairs({ g, w }) do
						m.nextAttack, m.asleep, m.spread = 0, false, 0.5
						table.insert(team, m)
					end
					g.target, w.target = "a", "b"
					local near = { hero("a", 1), hero("b", 3) }
					M.think(g, now, near, count)
					local later = g.windupUntil - 0.6 -- укус пришёлся бы почти вместе с ударом о землю
					M.think(w, later, near, count)
					check("круг голема и укус по соседу разведены", w.windupUntil == nil and w.nextAttack > later)
					w.nextAttack = 0
					w.root.CFrame = CFrame.new(40, w.root.Position.Y, 1500)
					M.think(w, later, { hero("a", 1), hero("b", 41) }, count)
					check("сосед вне круга: волк не ждёт", w.windupUntil ~= nil)
					M.destroy(g)
					M.destroy(w)
				end
				M.destroy(x)
				M.think(z, z.nextAttack, { hero("a", 1), hero("b", 2) }, count)
				check("погибший не держит очередь", waited and z.windupUntil ~= nil)
				for _, m in ipairs(pack) do
					M.destroy(m)
				end
			end
			local wolf = beast("Wolf")
			t = os.clock() + 5
			M.think(wolf, t, { hero("a", 2), hero("b", 3) }, api)
			local bite = wolf.bite
			M.think(wolf, wolf.windupUntil + 0.01, { hero(bite == "a" and "b" or "a", 2) }, api)
			check("цель волка вышла: другого без замаха не кусает", bite ~= nil and #hits == 0 and wolf.windupUntil == nil)
			M.think(wolf, wolf.nextAttack + 0.01, { hero("b", 2) }, api)
			M.think(wolf, wolf.windupUntil + 0.01, { hero("b", 2) }, api)
			check("новый замах: укус достаётся тому, кто его видел", #hits == 1 and hits[1] == "b")
			M.destroy(wolf)
			do -- прыжком волк на экране вышел вперёд корня: меч достаёт туда, где он виден, а потом снова только до корня
				local w = beast("Wolf")
				t = os.clock() + 5
				M.think(w, t, { hero("a", 2) }, api)
				t = w.windupUntil + 0.01
				M.think(w, t, { hero("a", 13) }, api)
				local from, back = Vector3.new(13, 113, 1500), Vector3.new(-9, 113, 1500)
				local function far(at, now)
					return (at - M.hitPoint(w, at, now)) * Vector3.new(1, 0, 1)
				end
				local reach = require("Config").Hero.reach + require("Config").Hero.reachSlack
				check("меч достаёт волка, который приземлился впереди корня", #hits == 0 and far(from, t + 0.3).Magnitude < 7 and far(from, t + 0.3).Magnitude > 5)
				check("запас от прыжка проходит и сзади не мешает", far(from, t + 1.6).Magnitude > reach and math.abs(far(back, t + 0.3).Magnitude - 9) < 0.5)
				-- пинг: волк на сервере уже отошёл, а игрок видит его на прежнем месте; дальше 0,35 с назад не верим
				w.leap, w.trail = nil, {}
				for i = 0, 5 do
					table.insert(w.trail, { t = t + i * 0.1, pos = w.root.Position - Vector3.new(20 * i * 0.1 - 10, 0, 0) })
				end
				local base = w.root.Position.X
				local function seenX(ago)
					return M.hitPoint(w, Vector3.new(base + 30, 113, 1500), t + 0.5, ago).X - base
				end
				check("удар с задержкой меряется по тому, что видел игрок", math.abs(seenX(0.25) - 5) < 0.1 and math.abs(seenX(9) - 7) < 0.1 and seenX(0) < 0.1)
				M.destroy(w)
			end
			-- волк и герой, который 40 с ходит кругами радиусом 20: ходока волк иногда достаёт, спринт и рывок уводят
			local function rounds(speed, dodge)
				local w, t0 = beast("Wolf"), os.clock() + 50
				w.root.CFrame = CFrame.new(20, w.root.Position.Y, 1495)
				w.leash, w.center = nil, nil
				local a, swings, seen, vel = 0, 0, nil, Vector3.zero
				for i = 0, 1200 do
					local now = t0 + i / 30
					local late = dodge and w.windupUntil and w.windupUntil - now < 0.3
					local v = late and 45 or speed
					a += v / 30 / 20
					local h = { player = "a", root = { Position = Vector3.new(20 * math.cos(a), w.root.Position.Y, 1500 + 20 * math.sin(a)),
						AssemblyLinearVelocity = Vector3.new(-math.sin(a), 0, math.cos(a)) * v } }
					if i % 3 == 0 then
						M.think(w, now, { h }, api)
					end
					if w.windupUntil and w.windupUntil ~= seen then
						seen, swings = w.windupUntil, swings + 1
					end
					local goal, at = rawget(w.hum, "__moveTo"), w.root.Position
					local d = goal and Vector3.new(goal.X - at.X, 0, goal.Z - at.Z) or Vector3.zero
					local want = d.Magnitude > 0.3 and d.Unit * w.hum.WalkSpeed or Vector3.zero
					vel = vel:Lerp(want, 0.35)
					w.root.CFrame = CFrame.new(at + vel / 30)
				end
				M.destroy(w)
				return #hits, swings
			end
			-- герой стоял рядом и на замахе побежал прочь: сколько укусов из шести его достали
			local function leave(speed)
				local n = 0
				for k = 1, 6 do
					local w, t0 = beast("Wolf"), os.clock() + 90 + k * 9
					w.root.CFrame, w.attacks = CFrame.new(0, w.root.Position.Y, 1504), k
					local z, vel = 1500, Vector3.zero
					for i = 0, 45 do
						local v = w.windupUntil and speed or 0
						z -= v / 30
						if i % 3 == 0 then
							M.think(w, t0 + i / 30, { { player = "a", root = { Position = Vector3.new(0, w.root.Position.Y, z), AssemblyLinearVelocity = Vector3.new(0, 0, -v) } } }, api)
						end
						if #hits > 0 then
							n += 1
							break
						end
						local goal, at = rawget(w.hum, "__moveTo"), w.root.Position
						local d = goal and Vector3.new(goal.X - at.X, 0, goal.Z - at.Z) or Vector3.zero
						vel = vel:Lerp(d.Magnitude > 0.3 and d.Unit * w.hum.WalkSpeed or Vector3.zero, 0.35)
						w.root.CFrame = CFrame.new(at + vel / 30)
					end
					M.destroy(w)
				end
				return n
			end
			local stay, off, sprint = leave(0), leave(16), leave(21.6)
			print(string.format("-- герой уходит от замаха: стоит — %d из 6, шагом — %d, спринтом — %d", stay, off, sprint))
			check("от замаха: стоящего кусает всегда, спринт спасает", stay == 6 and sprint == 0)
			local walk, walkSwings = rounds(16)
			local fast, fastSwings = rounds(21.6)
			local dash, dashSwings = rounds(16, true)
			print(string.format("-- волк за бегущим 40 с: шагом %d из %d, спринтом %d из %d, с рывком %d из %d", walk, walkSwings, fast, fastSwings, dash, dashSwings))
			check("волк иногда достаёт идущего кругами", walk > 0 and walk < walkSwings)
			check("рывок и спринт уводят от волка", dash == 0 and fast <= 1)
		end

		-- Арка 2: время вышло
		go(2)
		check("бой с парой волков начат", last("State").run ~= nil and last("State").run.level == 2)
		hum.Health = hum.MaxHealth
		root.CFrame = CFrame.new(root.Position.X, root.Position.Y, root.Position.Z - 200) -- убежал от волков
		Request:__fire(A, "skip")
		check("выход босса можно пропустить", last("State").run.intro == nil)
		Request:__fire(A, "skip") -- лишнее нажатие ничего не меняет
		step(Rules.Levels[2].time + 0.3)
		check("время вышло: ярость, герой ещё жив", last("State").run ~= nil and last("State").run.enraged and hum.Health > 0)
		step(Rules.ENRAGE_DELAY + 0.3)
		res = last("State", function(d) return d.result end)
		check("ярость убивает одним ударом даже издалека", hum.Health == 0 and res and res.result.win == false and string.find(res.result.text, "ярость") ~= nil)
		step(2)
		check("после проигрыша арена пуста", (function()
			for _, d in ipairs(c.Parent and c:GetChildren() or {}) do
				if d:GetAttribute("TrialMonster") then
					return false
				end
			end
			return last("State").arena == nil
		end)())
		check("арка 3 по-прежнему закрыта", last("State").reached == 2)
		step(2)

		-- Уровень 2: гибель героя (персонаж создан после игрока: о нём Арена узнаёт по CharacterAdded)
		A.CharacterAdded:__fire(body)
		step(0.5)
		hum.Health = hum.MaxHealth
		mine.trials.elixirs = 1
		go(2)
		check("эликсир во время показа обещан, но не потрачен", last("State").run.limit == Rules.Levels[2].time + Rules.ELIXIR_SECONDS and mine.trials.elixirs == 1)
		check("повторная попытка: выход снова полный", last("State").run.intro and last("State").run.intro.full == true)
		Bosses.AlwaysFull = false -- дальше проверяем и короткий показ: он остался в запасе
		hum.Health = 0
		hum.Died:__fire()
		res = last("State", function(d) return d.result end)
		check("погиб во время показа: эликсир остался", mine.trials.elixirs == 1)
		check("гибель героя заканчивает бой", res and res.result.win == false and string.find(res.result.text, "Герой пал. " .. Rules.Levels[2].fell, 1, true) ~= nil and last("State").run == nil)
		check("после гибели игрок всё ещё на Арене", Trials.isInside(A))

		-- Выход по кнопке: место свободно, меч вернулся
		step(2)
		Request:__fire(A, "leave")
		check("выход: место бойца свободно", string.find(dummy.Parent.Plate.Sign.Text.Text, "Аня") == nil and #dummy.Parent.Rack:GetChildren() == 0
			and not Trials.isInside(A) and A:GetAttribute("InTrials") == nil)
		check("выход: меч снова виден, оружия Арены нет", body:FindFirstChild("TrialStick") == nil and weaponAlpha(body) == 0)

		-- Снова вход, и начался матч: Арена отпускает, прогресс остался
		body, hum, root = newBody()
		A.Character = body
		A.CharacterAdded:__fire(body)
		check("повторный вход", Trials.enter(A) == true)
		check("прогресс сохранился между входами", last("State").reached == 2 and last("State").weapon == 2)
		go(2)
		Request:__fire(A, "skip")
		check("бой начался: эликсир потрачен, время длиннее", mine.trials.elixirs == 0 and last("State").run.elixir == Rules.ELIXIR_SECONDS
			and math.abs(last("State").run.endsAt - clock - Rules.Levels[2].time - Rules.ELIXIR_SECONDS) < 0.01)
		A:SetAttribute("MatchSide", 2)
		check("начало матча забирает с Арены", not Trials.isInside(A))
		A:SetAttribute("MatchSide", nil)
		step(3)

		-- Группа. У Бори и Веры свои профили: у Бори оружие 9 уровня, у Веры первого
		local profiles = {}
		local Schema = require("ProfileSchema")
		require("Profiles").get = function(p)
			profiles[p] = profiles[p] or Schema.defaults()
			return profiles[p]
		end
		require("Profiles").update = function(p, fn)
			return fn(profiles[p])
		end
		local function join(name, id, weapon, reached)
			local p = Instance.new("Player")
			p.Name, p.UserId = name, id
			p.Parent = PlayersService
			table.insert(list, p)
			local b, h, r = newBody()
			b.Name = name
			p.Character = b
			PlayersService.PlayerAdded:__fire(p)
			local t = require("Profiles").get(p).trials
			t.weapon, t.reached = weapon, reached
			Trials.enter(p)
			return p, h, r
		end
		local function of(p, remote, pred)
			for i = #__FIRED, 1, -1 do
				local f = __FIRED[i]
				if f.remote == remote and f.player == p and (not pred or pred(f.data)) then
					return f.data
				end
			end
		end
		local mineA = require("Profiles").get(A).trials
		mineA.weapon, mineA.reached = 5, 6
		body, hum, root = newBody()
		A.Character = body
		A.CharacterAdded:__fire(body)
		Trials.enter(A)
		local B, hB, rB = join("Боря", 202, 9, 9)
		local V, hV, rV = join("Вера", 303, 3, 5)
		local G, _, rG = join("Гена", 404, 1, 1)
		check("у каждого бойца свой манекен", (function()
			local seen, n = {}, 0
			for _, m in ipairs(hub():GetChildren()) do
				local id = m:GetAttribute("Owner")
				if m.Name == "Spot" and id then
					n += seen[id] and 0 or 1
					seen[id] = true
				end
			end
			return n == 4
		end)())
		check("вошедшие вместе не стоят друг в друге", (rB.Position - root.Position).Magnitude > 2.5 and (rV.Position - rB.Position).Magnitude > 2.5)

		onPad(5)
		onPad(5, rG)
		check("новичка к пятому боссу не взяли", of(G, "State").pad.refused == "locked" and #last("State").pad.members == 1)
		rG.CFrame = CFrame.new(0, 43, 1410)
		Request:__fire(A, "pad", 3, true)
		onPad(5, rB)
		check("не друга платформа не берёт", of(B, "State").pad.refused == "friends")
		Request:__fire(B, "pad", 4, false)
		check("не старший настройки не меняет", last("State").pad.size == 3 and last("State").pad.friends)
		Request:__fire(A, "pad", nil, false)
		step(0.2)
		check("вход открыт всем: Боря в группе", #last("State").pad.members == 2 and of(B, "State").pad.refused == nil)
		onPad(5, rV)
		check("собрались трое из трёх: отсчёт пошёл сам", #last("State").pad.members == 3 and last("State").pad.startAt ~= nil)
		step(Arena.COUNTDOWN + 0.3)
		run = last("State").run
		check("втроём на одной арене", run and #run.group == 3 and of(B, "State").arena == last("State").arena and of(V, "State").arena == last("State").arena)
		check("платформа снова свободна, Гена остался внизу", of(G, "State").run == nil and Trials.isInside(G))
		local golem = beasts()[1]
		local gh = golem:FindFirstChildOfClass("Humanoid")
		check("здоровье босса на троих ×2,2", math.abs(gh.MaxHealth - 2.2 * Rules.packHp(5)[1]) < 0.01)
		check("бьют с силой самого слабого", run.weakest == "Вера" and math.abs(run.damage - math.floor(Rules.weaponDamage(3) * Rules.levelShare(3, 5) + 0.5)) <= 0)
		Request:__fire(A, "skip")
		Request:__fire(B, "skip")
		check("показ пропускают все вместе", last("State").run.intro ~= nil and last("State").run.skips == 2)
		Request:__fire(V, "skip")
		check("все согласны: бой", last("State").run.intro == nil)

		-- удары: у каждого своя очередь, сила одна
		local function near(r, side)
			local p = golem.PrimaryPart.Position
			local from = Vector3.new(p.X + side, r.Position.Y, p.Z - 4)
			r.CFrame = CFrame.lookAt(from, Vector3.new(p.X, from.Y, p.Z))
		end
		near(root, -2)
		near(rB, 0)
		near(rV, 2)
		clock += 1
		local before = gh.Health
		Attack:__fire(B, "light", { golem }, {})
		local byB = before - gh.Health
		Attack:__fire(V, "light", { golem }, {})
		local byV = before - byB - gh.Health
		check("сильный и слабый бьют одинаково (" .. byB .. " и " .. byV .. ")", byB > 0 and math.abs(byB - byV) <= 1 + byB)
		local hits = 0
		for _, f in ipairs(__FIRED) do
			hits += f.remote == "Hit" and f.player == A and f.data.attacker == B and 1 or 0
		end
		check("удары товарища видны", hits > 0)

		-- удар о землю достаёт всех, кто в круге
		for _, h in ipairs({ hum, hB, hV }) do
			h.MaxHealth, h.Health = 1000, 1000
		end
		for _ = 1, 60 do
			near(root, -2)
			near(rB, 0)
			near(rV, 2)
			step(0.1)
			if hum.Health < 1000 then
				break
			end
		end
		check("круг голема достал всех троих", hum.Health < 1000 and hB.Health < 1000 and hV.Health < 1000)

		-- Вера пала: бой идёт дальше, вернулась к манекену; Аня не бьёт и награды не получит
		hV.Health = 0
		hV.Died:__fire()
		check("павший узнал, что группа бьётся", string.find(of(V, "State", function(d) return d.result end).result.text, "Группа ещё бьётся") ~= nil and last("State").run ~= nil)
		body, hV, rV = newBody() -- возродилась у манекена, вышла и вернулась: старый бой её больше не касается
		V.Character = body
		V.CharacterAdded:__fire(body)
		step(0.3)
		Request:__fire(V, "leave")
		Trials.enter(V)
		local n = 0
		while gh.Health > 0 and n < 4000 do
			n += 1
			hum.Health, hB.Health = 1000, 1000
			root.CFrame = CFrame.new(golem.PrimaryPart.Position + Vector3.new(0, 0, -30))
			near(rB, 0)
			clock += 0.45
			Attack:__fire(B, "light", { golem }, {})
		end
		Request:__fire(B, "leave") -- вышел в тот же миг, до следующего шага сервера
		Trials.enter(B)
		step(0.3)
		check("павшая и ушедшая не получает победу старого боя", string.find(of(V, "State", function(d) return d.result end).result.text, "Группа ещё бьётся") ~= nil
			and require("Profiles").get(V).trials.best["5"] == nil)
		check("босс повержен за " .. n .. " ударов (" .. math.floor(gh.Health) .. ")", gh.Health <= 0)
		local rA, rR = last("State", function(d) return d.result end).result, of(B, "State", function(d) return d.result end).result
		check("Боря победил с наградой", rR.win and string.find(rR.text, "Печати") ~= nil)
		check("кто не бил, тот без награды: " .. string.gsub(rA.text, "\n", " / "), rA.win and string.find(rA.text, "Награды нет") ~= nil and mineA.best["5"] == nil)
		step(6)
		check("после победы все внизу", last("State").arena == nil and of(B, "State").arena == nil)

		-- Боря остался без героя, пока ехала платформа: бой начинается без него и рассчитан на одного
		local HeroesM = require("Heroes")
		local realTeleport = HeroesM.teleport
		local bodies, lost = {}, { [B] = true }
		HeroesM.teleport = function(p, ...)
			if not lost[p] then
				return realTeleport(p, ...)
			end
			bodies[p] = bodies[p] or p.Character
			p.Character = nil
		end
		hum.Health, hB.Health = 1000, 1000
		mineA.reached = 10
		onPad(5)
		Request:__fire(A, "pad", 2, false)
		onPad(5, rB)
		step(Arena.COUNTDOWN + 0.5)
		step(3)
		run = last("State").run
		check("не доехал: бой без него, босс на одного", run ~= nil and #run.group == 1 and run.weakest == nil and #beasts() > 0
			and math.abs(beasts()[1]:FindFirstChildOfClass("Humanoid").MaxHealth - Rules.packHp(5)[1]) < 0.01)
		check("не доехал: остался внизу и знает почему", of(B, "State").run == nil and Trials.isInside(B)
			and string.find(of(B, "State", function(d) return d.result end).result.text, "Встаньте на платформу") ~= nil)
		B.Character = bodies[B]
		rB.CFrame = CFrame.new(0, 43, 1410)
		-- клиент вернул Аню вниз уже во время боя: сервер ставит её обратно на песок и снимает с якоря
		root.CFrame = CFrame.new(0, 43, 1410)
		step(2.5)
		check("героя вернуло вниз: снова на арене, не на якоре", root.Position.Y > 100 and not root.Anchored)
		Request:__fire(A, "leave")
		step(3)
		Trials.enter(A)
		lost[A] = true
		onPad(5)
		Request:__fire(A, "start")
		step(Arena.COUNTDOWN + 0.5)
		step(5)
		check("никто не доехал: боя нет, арена свободна", last("State").run == nil and #beasts() == 0)
		A.Character = bodies[A]
		lost = {}
		-- перенос вернулся, никого не сдвинув (его отменил другой): сервер ставит героя сам
		HeroesM.teleport = function() end
		onPad(5)
		Request:__fire(A, "start")
		step(Arena.COUNTDOWN + 3)
		check("перенос отменён: герой всё равно на арене", last("State").run ~= nil and root.Position.Y > 100)
		Request:__fire(A, "leave")
		step(3)
		HeroesM.teleport = realTeleport
		Trials.enter(A)

		-- Боря погиб, пока ехал подъём: группа победила без него, награды ему нет
		hum.Health, hB.Health = 1000, 1000
		onPad(5)
		Request:__fire(A, "pad", 2, false)
		onPad(5, rB)
		local sealsB = require("Profiles").get(B).currencies.seals
		HeroesM.teleport = function(p, ...)
			if p == B then
				hB.Health = 0
				hB.Died:__fire()
				return
			end
			return realTeleport(p, ...)
		end
		step(Arena.COUNTDOWN + 0.5)
		HeroesM.teleport = realTeleport
		do
			check("погиб до босса: сказано, что бой без него", string.find(of(B, "State", function(d) return d.result end).result.text, "до начала боя") ~= nil)
			step(2)
			step(14) -- выход босса
			local target = beasts()[1]
			local th = target:FindFirstChildOfClass("Humanoid")
			local n = 0
			while th.Health > 0 and n < 4000 do
				n += 1
				hum.Health = 1000
				local p = target.PrimaryPart.Position
				root.CFrame = CFrame.lookAt(Vector3.new(p.X, root.Position.Y, p.Z - 4), Vector3.new(p.X, root.Position.Y, p.Z))
				clock += 0.45
				Attack:__fire(A, "light", { target }, {})
			end
			step(0.3)
			check("погиб до босса: победа группы ему не засчитана", last("State", function(d) return d.result end).result.win and th.Health <= 0
				and require("Profiles").get(B).currencies.seals == sealsB and string.find(of(B, "State", function(d) return d.result end).result.text, "до начала боя") ~= nil)
			step(7)
			hB.Health = 1000
			rB.CFrame = CFrame.new(0, 43, 1410)
		end

		do -- вышел из боя сам, а мир у лобби грузится пять секунд: арена стоит, пока герой на ней
			hum.Health = 1000
			onPad(5)
			Request:__fire(A, "start")
			step(Arena.COUNTDOWN + 3)
			local busyBefore = root.Position.Y > 100
			local held = {}
			local lobby = Instance.new("Part")
			lobby.Name, lobby.CFrame, lobby.Parent = "LobbySpawn", CFrame.new(0, 5, 0), workspace
			HeroesM.teleport = function(p, ...)
				table.insert(held, table.pack(p, ...))
			end
			Request:__fire(A, "leave")
			step(4) -- бой закрыт через 1,5 с, герой всё ещё на песке
			check("вышел сам: перенос запрошен (" .. #held .. "), герой ещё на арене (" .. root.Position.Y .. ")", busyBefore and #held == 1 and root.Position.Y > 100)
			check("вышел сам: арена ждёт ушедшего (" .. Trials.busyArenas() .. ")", Trials.busyArenas() == 1)
			HeroesM.teleport = realTeleport
			realTeleport(table.unpack(held[1], 1, held[1].n))
			step(1)
			check("ушёл с песка: арена свободна", Trials.busyArenas() == 0)
			-- перенос отменён: через двадцать секунд героя ставят в лобби, и только потом арену отдают
			Trials.enter(A)
			onPad(5)
			Request:__fire(A, "start")
			step(Arena.COUNTDOWN + 3)
			HeroesM.teleport = function() end
			Request:__fire(A, "leave")
			step(15)
			local waits = Trials.busyArenas() == 1 and root.Position.Y > 100
			step(7)
			check("перенос отменён: герой в лобби, арена свободна", waits and root.Position.Y < 20 and Trials.busyArenas() == 0)
			HeroesM.teleport = realTeleport
			Trials.enter(A)
			-- подружились прямо в игре: «только друзья» пускает без смены сервера
			local yes = false
			local function answer() return false end -- Roblox помнит прежний ответ, новое видно только в списке друзей
			local reads = 0
			PlayersService.GetFriendsAsync = function(_, id)
				reads += 1
				local page = 1
				return { IsFinished = false, GetCurrentPage = function() return page == 2 and yes and { { Id = id == A.UserId and B.UserId or A.UserId } } or {} end,
					AdvanceToNextPageAsync = function(self) page, self.IsFinished = 2, true end }
			end
			rawset(A, "IsFriendsWith", answer)
			rawset(B, "IsFriendsWith", answer)
			step(700) -- прежний ответ забыт
			onPad(5)
			Request:__fire(A, "pad", 2, true)
			onPad(5, rB)
			step(1)
			local before = #last("State").pad.members
			yes = true
			step(50)
			local run = last("State").run -- двое из двух: отсчёт пошёл сам, и бой уже идёт
			check("подружились в игре: друг поднялся вместе (" .. before .. "), список прочитан раз: " .. reads, before == 1 and run ~= nil and #run.group == 2 and reads >= 1 and reads <= 2)
			Request:__fire(B, "leave")
			step(1)
			Trials.enter(B)
			rB.CFrame = CFrame.new(0, 43, 1410)
			Request:__fire(A, "leave")
			step(3)
			Trials.enter(A)
			do -- старший вышел из игры, пока Roblox отвечал о друзьях: список за ним не остаётся
				local X, Y = join("Ксения", 901, 5, 5), join("Юра", 902, 5, 5)
				local rX, rY = X.Character.HumanoidRootPart, Y.Character.HumanoidRootPart
				rawset(X, "IsFriendsWith", function() return false end)
				step(40) -- прежние списки устарели
				onPad(5, rX)
				Request:__fire(X, "pad", 2, true)
				onPad(5, rY)
				step(1)
				local ask, spawn, waits = PlayersService.GetFriendsAsync, task.spawn, {}
				task.spawn = function(f, ...) -- настоящий поток: Roblox отвечает не сразу
					assert(coroutine.resume(coroutine.create(f), ...))
				end
				local function slow(answer)
					return function(...)
						table.insert(waits, coroutine.running())
						coroutine.yield()
						return answer(...)
					end
				end
				local function quit()
					PlayersService.PlayerRemoving:__fire(X)
					X.Parent = nil
					for _, co in ipairs(waits) do
						assert(coroutine.resume(co))
					end
				end
				PlayersService.GetFriendsAsync = slow(ask)
				step(46)
				local asked = #waits
				quit()
				check("вышел во время запроса списка: в памяти его нет (" .. asked .. ", " .. Trials.friendLists() .. ")", asked == 1 and Trials.friendLists() == 0)
				-- то же, но не ответил ещё первый вопрос, до списка
				X.Parent, waits = PlayersService, {}
				Trials.enter(X)
				onPad(5, rX)
				Request:__fire(X, "pad", 2, true)
				onPad(5, rY)
				step(1) -- первый ответ «нет»
				rawset(X, "IsFriendsWith", slow(function() return false end))
				step(46)
				asked = #waits
				quit()
				check("вышел до запроса списка: он не заводится (" .. asked .. ", " .. Trials.friendLists() .. ")", asked == 1 and Trials.friendLists() == 0)
				PlayersService.GetFriendsAsync, task.spawn = ask, spawn
				Trials.leave(Y)
				for _, p in ipairs({ X, Y }) do
					table.remove(list, table.find(list, p))
					p.Character:Destroy()
				end
			end
			-- один нажал «Пропустить», второй вышел: ждать больше некого
			onPad(5)
			Request:__fire(A, "pad", 2, false)
			onPad(5, rB)
			step(Arena.COUNTDOWN + 3)
			Request:__fire(A, "skip")
			local waiting = last("State").run.intro ~= nil and last("State").run.skips == 1
			Request:__fire(B, "leave")
			check("пропустил один, второй вышел: бой начался", waiting and last("State").run.intro == nil)
			step(1)
			Trials.enter(B)
			rB.CFrame = CFrame.new(0, 43, 1410)
			Request:__fire(A, "leave")
			step(2)
			Trials.enter(A)
		end

		-- Две группы сразу: у каждой своя арена
		onPad(1)
		Request:__fire(A, "start")
		onPad(2, rB)
		Request:__fire(B, "start")
		step(Arena.COUNTDOWN + 0.5)
		check("две арены одновременно", last("State").arena and of(B, "State").arena and last("State").arena ~= of(B, "State").arena)
		PlayersService.PlayerRemoving:__fire(B)
		check("вышел из игры: место свободно", not Trials.isInside(B))
		Request:__fire(A, "leave")
		step(3)
		local free = 0
		for _, m in ipairs(workspace.TrialCorridors:GetChildren()) do
			free += string.sub(m.Name, 1, 6) == "Arena_" and 1 or 0
		end
		check("лишние арены убраны, одна про запас", free == 1)
		do -- мест двенадцать: лишний ждёт и получает первое освободившееся
			local crowd = {}
			local function owned(p)
				for _, m in ipairs(hub():GetChildren()) do
					if m.Name == "Spot" and m:GetAttribute("Owner") == p.UserId then
						return true
					end
				end
				return false
			end
			for i = 1, 20 do
				local p = join("Гость" .. i, 1000 + i, 1, 1)
				table.insert(crowd, p)
				if not owned(p) then
					break
				end
			end
			local late = crowd[#crowd]
			local waits = not owned(late) and of(late, "State").noSpot == true
			Trials.leave(crowd[1])
			check("мест нет: лишний ждёт и получает освободившееся", waits and owned(late) and not owned(crowd[1]) and of(late, "State").noSpot == nil)
			for i = 2, #crowd do
				Trials.leave(crowd[i])
			end
			for _, p in ipairs(crowd) do
				table.remove(list, table.find(list, p))
				p.Character:Destroy()
			end
		end

		-- Сменили графику посреди боя: зрителей сразу другое число, настроение прежнее
		PlayersService.LocalPlayer = A
		local gui = Instance.new("PlayerGui")
		gui.Name, gui.Parent = "PlayerGui", A
		local Seats, Lite = require("ArenaCrowd"), require("LiteMode")
		Seats.fill(CFrame.new(0, 0, 3000))
		local many = Seats.count()
		Seats.refresh()
		check("графика та же: никого не пересаживаем", Seats.count() == many)
		game:GetService("RunService").Heartbeat.Wait = function() end -- лёгкий режим обходит мир порциями
		Lite.set(not Lite.isOn())
		Seats.refresh()
		check("графику сменили: зрителей " .. many .. " и " .. Seats.count(), Seats.count() ~= many and Seats.count() > 0)
		Lite.set(not Lite.isOn())
		Seats.clear()

		-- Модели скачались после постройки запасной арены: к следующему бою она строится заново
		local HD = require("ArenaHD")
		local ready, dressed = HD.ready, HD.arena
		local before = ready() -- в trials@hd запасная уже с моделями: перестраивать нечего
		local did = 0
		HD.ready = function() return true end
		HD.arena = function() did += 1 end
		for _, m in ipairs(workspace.TrialCorridors:GetChildren()) do
			if string.sub(m.Name, 1, 6) == "Arena_" then
				m:SetAttribute("Old", true)
			end
		end
		Trials.enter(A)
		body, hum, root = newBody()
		A.Character = body
		A.CharacterAdded:__fire(body)
		step(0.3)
		onPad(1)
		Request:__fire(A, "start")
		step(Arena.COUNTDOWN + 0.5)
		local name = last("State").arena
		local now = name and workspace.TrialCorridors:FindFirstChild(name)
		check("запасная арена получила модели", now ~= nil and (before and did == 0 or not before and did == 1 and now:GetAttribute("Old") == nil))
		HD.ready, HD.arena = ready, dressed

		for _, line in ipairs(checks) do
			print("-- " .. line)
		end
	end
end

-- Своя база игрока (HomeBase): замок расы далеко за краем карты, жители на своих местах.
-- render.py homebase@Temple — за расу; без расы — Королевство.
if SCENARIO == "homebase" then
	local Rules = require("HomeBaseRules")
	local race = RACE1 or "Kingdom"
	local cx, cz = Rules.slotCenter(1)
	local origin = CFrame.new(cx, Config.Map.BaseHeight, cz)
	local model = Instance.new("Model")
	model.Name = "HomeBase"
	Visuals.buildHomeCastle(race, origin, model)
	Visuals.buildHomeGround(origin, model)
	local residents = Rules.defaultResidents(race)
	for _, extra in ipairs({ "Spear", "Cavalry", "Archer", "Archer", "Siege", "Siege" }) do
		table.insert(residents, { race = race, class = extra }) -- все двенадцать мест
	end
	for i, spot in ipairs(Rules.stations(residents)) do
		local r = residents[i]
		local cf = CFrame.lookAt(Vector3.new(spot.x, 0, spot.z), Vector3.new(spot.tx, 0, spot.tz))
		Visuals.buildResident(r.race, r.class, 1, origin * cf, model)
	end
	-- метки узлов дорожек: красные столбики
	for _, n in ipairs(Rules.Nodes) do
		local p = Instance.new("Part")
		p.Size = Vector3.new(1.5, 14, 1.5)
		p.CFrame = origin * CFrame.new(n[1], 7, n[2])
		p.Color = Color3.fromRGB(255, 0, 0)
		p.Parent = model
	end
	model.Parent = workspace
	print(string.format("-- деталей в базе: %d", #model:GetDescendants()))
end

if SCENARIO == "home" then
	-- локация базы расы целиком, все здания построены: home@Kingdom; пустые места: home@Kingdom-empty,
	-- конец квеста: таблички, один контур, управляющий и дорожка к нему — home@Kingdom-quest
	local race, empty = string.match(RACE or "Kingdom", "^(%w+)(.*)$")
	local Homes, HomeWorlds, Rules = require("Homes"), require("HomeWorlds"), require("HomeBaseRules")
	assert(Homes.has(race), "у расы " .. race .. " своей локации пока нет")
	local land = HomeWorlds.get(race)
	local cx, cz = Rules.slotCenter(1)
	local origin = CFrame.new(cx, land.level, cz)
	local model = Instance.new("Model")
	model.Parent = workspace
	local built = {}
	for _, p in ipairs(land.plots) do
		built[p.id] = empty == ""
	end
	for _, p in ipairs(land.plots) do
		local m = land.material and land.material(p.x, p.z, land.height(p.x, p.z))
		assert(m ~= "Grass" and m ~= "LeafyGrass", "трава под зданием " .. p.id)
	end
	local home = Homes.build(race, origin, model, built)
	assert((model:GetAttribute("Houses") or 0) == (empty == "" and land.village or 0), "домов на острове не столько, сколько положено")
	assert(HomeWorlds.houses(land, 1) <= math.max(1, land.village or 0) and (not land.village or HomeWorlds.houses(land, 1) >= 1), "первое здание приводит первый дом")
	for _, id in ipairs({ "sawmill", "quarry" }) do -- ставит их HomeBase.Quest
		if land[id] then
			Homes.work(home, race, id, Homes.frame(land, origin, land[id]), model, empty ~= "-empty")
		end
	end
	Homes.desk(origin * CFrame.new(9, 0, -20), model)
	if empty == "-quest" then
		local Quest = require("HomeQuest")
		for i, p in ipairs(land.plots) do
			local offer = require("Economy").plotOffer(require("ProfileSchema").defaults(), race, land.plots, p.id)
			local face = Homes.board(home, p, model, offer.price, offer.rate)
			local lines = {}
			for _, l in ipairs(face:FindFirstChild("Price"):GetChildren()) do
				table.insert(lines, l.Text)
			end
			print(string.format("-- board|%.2f,%.2f,%.2f|%s|%s", face.Position.X, face.Position.Y, face.Position.Z, table.concat(face.CFrame.r, ","), table.concat(lines, ";")))
			if i == 3 and race == "Kingdom" then
				local ghost = Instance.new("Model")
				require("KingdomLand").building(home.ctx, p, Homes.frame(land, origin, p), ghost)
				for _, d in ipairs(ghost:GetDescendants()) do
					d:SetAttribute("Ghost", true)
				end
				ghost.Parent = model
			end
		end
		local g = Homes.frame(land, origin, Quest.steward(land))
		print(string.format("-- goblin|%.2f,%.2f,%.2f|%s", g.Position.X, g.Position.Y, g.Position.Z, table.concat(g.r, ",")))
		local to = Quest.steward(land)
		local marks = Quest.marks(Quest.path(land, { land.quarry.x * 0.9, land.quarry.z * 0.9 }, { to.x, to.z + 5 }), 4, 200)
		for i, m in ipairs(marks) do
			local at = Vector3.new(m[1], Quest.floor(land, m[1], m[2]) + 0.4, m[2])
			local cf = origin * CFrame.lookAt(at, at + Vector3.new(m[3], 0, m[4]))
			for _, e in ipairs(i % 2 == 0 and { { 1.1, 4, 0, 0 } } or { { 1.1, 4, 0, 0 }, { 0.7, 2.6, -0.8, -40 }, { 0.7, 2.6, 0.8, 40 } }) do
				local q = Instance.new("Part")
				q.Size, q.Material, q.Color, q.CanCollide = Vector3.new(e[1], 0.15, e[2]), Enum.Material.Neon, Color3.fromRGB(255, 214, 110), false
				q.CFrame = cf * CFrame.new(e[3], e[4] ~= 0 and 0.15 or 0, 0) * CFrame.Angles(0, math.rad(e[4]), 0)
				q.Parent = model
			end
		end
	end
	for _, m in ipairs(model:GetDescendants()) do -- в игре детали под готовой моделью убирает LobbyHD
		if string.match(tostring(m:GetAttribute("HD")), "^Work") then
			m:ClearAllChildren()
		end
	end
	local list = {}
	for i = 1, 12 do
		list[i] = { race = race, class = Rules.Classes[(i - 1) % 4 + 1] }
	end
	for i, s in pairs(Rules.stations(list, land)) do
		local y = land.height(s.x, s.z)
		Visuals.buildResident(race, list[i].class, 1, origin * CFrame.lookAt(Vector3.new(s.x, y, s.z), Vector3.new(s.tx, y, s.tz)), model)
	end
	local parts, solid, sites = 0, 0, 0
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			parts += 1
			solid += d.CanCollide and 1 or 0
		elseif d:IsA("Model") and d:GetAttribute("HD") then
			sites += 1
			local f, b = d:GetAttribute("Frame"), d:GetAttribute("Box")
			local p = f.Position
			print(string.format("-- site|%s|%.2f,%.2f,%.2f|%s|%.2f,%.2f,%.2f|%s|%s", d:GetAttribute("HD"), p.X, p.Y, p.Z, table.concat(f.r, ","), b.X, b.Y, b.Z, tostring(d:GetAttribute("exact") == true), tostring(d:GetAttribute("Ghost") == true)))
		end
	end
	-- в игре твёрдую форму зданий ставит LobbyHD вместе с готовой моделью
	local forms = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Model") and d:GetAttribute("HD") then
			table.insert(forms, d)
		end
	end
	for _, d in ipairs(forms) do
		if require("Solids").add(d, d:GetAttribute("HD"), d:GetAttribute("Frame"), d:GetAttribute("Box").Y) == 0 then
			local p = d.Parent
			assert(not (p.Name:match("^Plot_") and p:GetAttribute("Built")) or #p:GetChildren() > 1, "у здания нет твёрдой формы: " .. d:GetAttribute("HD"))
		end
	end
	-- дорожки жителей, места тренировок и точка входа не должны упираться в твёрдое
	local solidParts = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d.CanCollide and not d:FindFirstAncestor("Edge") then
			table.insert(solidParts, d)
		end
	end
	local function blocked(x, z)
		local p = origin * Vector3.new(x, land.height(x, z) + 3, z)
		for _, d in ipairs(solidParts) do
			local q, s = d.CFrame:PointToObjectSpace(p), d.Size
			if math.abs(q.X) < s.X / 2 + 0.8 and math.abs(q.Y) < s.Y / 2 + 0.8 and math.abs(q.Z) < s.Z / 2 + 0.8 then
				return d
			end
		end
		return nil
	end
	local function check(what, x, z)
		local d = blocked(x, z)
		if d then
			print(string.format("-- УПОР: %s (%.0f, %.0f) в деталь %s %.0f x %.0f x %.0f", what, x, z, d.Name, d.Size.X, d.Size.Y, d.Size.Z))
		end
	end
	for i, e in ipairs(land.edges) do
		local a, c = land.nodes[e[1]], land.nodes[e[2]]
		for t = 0, 1, 0.05 do
			check("ребро " .. i, a[1] + (c[1] - a[1]) * t, a[2] + (c[2] - a[2]) * t)
		end
	end
	for _, h in ipairs(land.homes) do
		local n = land.nodes[h.node]
		for t = 0, 0.9, 0.1 do
			check("путь к двери", n[1] + (h.door[1] - n[1]) * t, n[2] + (h.door[2] - n[2]) * t)
		end
	end
	for _, p in ipairs(land.plots) do -- место, где игрок начинает занятие
		if p.work and empty == "" then
			local q = CFrame.new(p.x, 0, p.z) * CFrame.Angles(0, math.rad(p.yaw), 0) * Vector3.new(p.work.use[1], 0, p.work.use[2])
			check("занятие " .. p.id, q.X, q.Z)
		end
	end
	check("вход", land.spawn.x, land.spawn.z)
	if land.arrive then
		for _, d in ipairs({ { 0, 0 }, { 2, 0 }, { -2, 0 } }) do
			check("первый приход", land.arrive.x + d[1], land.arrive.z + d[2])
		end
	end
	check("арка в лобби", land.exit.x, land.exit.z)
	check("арка испытаний", land.trials.x, land.trials.z)
	-- живность базы: старт, несколько кадров, остановка без следов
	local startLife = ({ Kingdom = require("KingdomLife"), Midnight = require("MidnightLife"), Temple = require("TempleLife"), Pirates = require("PiratesLife") })[race]
	if startLife then
		local bases = Instance.new("Folder")
		bases.Name = "HomeBases"
		bases.Parent = workspace
		model.Parent = bases
		local moving = {}
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("Model") and (d:GetAttribute("Bob") or d:GetAttribute("Spin")) then
				local p = Instance.new("Part")
				p.Size = Vector3.new(1, 1, 1)
				p.CFrame = d:GetAttribute("Frame") * CFrame.new(3, 2, 0)
				p.Parent = d
				table.insert(moving, { p, p.CFrame.Position })
			end
		end
		local before = #workspace:GetChildren()
		for _, lite in ipairs({ false, true }) do
			local stop = startLife({ origin = origin, land = land, lite = lite })
			for _ = 1, 30 do
				game:GetService("RunService").RenderStepped:__fire(0.03)
			end
			for _, m in ipairs(moving) do
				assert((m[1].CFrame.Position - m[2]).Magnitude > 1e-4, "живность: деталь с Bob или Spin стоит")
			end
			stop()
			for _, m in ipairs(moving) do
				assert((m[1].CFrame.Position - m[2]).Magnitude < 1e-3, "живность: после остановки деталь не вернулась")
			end
			assert(#workspace:GetChildren() == before, "живность: остановка оставила лишнее")
		end
		for _, m in ipairs(moving) do
			m[1]:Destroy()
		end
		model.Parent = workspace
		print("-- живность " .. race .. ": старт и остановка в порядке, качается и крутится моделей " .. #moving)
	end
	-- сетка рельефа для картинки с настоящими моделями (homehd.mjs)
	local reach, step = land.reach or land.radius, 4
	print(string.format("-- land|%.1f,%.1f,%.1f|%d|%d|%s", cx, land.level, cz, reach, step, tostring(land.water)))
	for z = -reach, reach, step do
		local row = {}
		for x = -reach, reach, step do
			local h = land.ground and land.ground(x, z) or land.height(x, z)
			table.insert(row, string.format("%.2f:%s", h, land.material and land.material(x, z, h) or "Grass"))
		end
		print("-- landrow|" .. table.concat(row, ","))
	end
	print(string.format("-- локация %s: деталей %d, твёрдых %d, заготовок HD %d", race, parts, solid, sites))
	local at = origin * CFrame.new(land.spawn.x, land.height(land.spawn.x, land.spawn.z), land.spawn.z) * CFrame.Angles(0, math.rad(land.spawn.yaw), 0)
	local eye, look = (at * CFrame.new(0, 9, 16)).Position, (at * CFrame.new(0, 8, -40)).Position
	print(string.format("-- spawn|%.1f,%.1f,%.1f|%.1f,%.1f,%.1f", eye.X, eye.Y, eye.Z, look.X, look.Y, look.Z))
end

if SCENARIO == "lobbycastle" then
	-- лобби — круглая площадь над обрывом: стена города, порталы, палатка, статуя, ущелье, замок за рекой
	local LobbyCastle = require("LobbyCastle")
	local model = LobbyCastle.build(workspace)
	require("QuestGoblin").build(model)
	require("LobbyCity").terrain(LobbyCastle.CENTER)
	-- площадь рабочая: точка появления и круги внутри преград, круги не налезают друг на друга и на твёрдые детали
	assert(LobbyCastle.contains(LobbyCastle.spawnPosition()), "лобби: точка появления вне площади")
	assert(LobbyCastle.fellFrom(LobbyCastle.CENTER + Vector3.new(-110, -60, 0)), "лобби: упавший в ущелье не замечен")
	assert(not LobbyCastle.fellFrom(Vector3.new(0, 40, 0)), "лобби: поле боя принято за ущелье")
	local spots, modes = { { p = LobbyCastle.spawnPosition(), r = 4 } }, {}
	for _, z in ipairs(model:FindFirstChild("Zones"):GetChildren()) do
		if z.Name == "LobbyZone" then
			modes[z:GetAttribute("Mode")] = true
			table.insert(spots, { p = z.Position, r = z:GetAttribute("Radius") })
		end
	end
	for _, id in ipairs({ "duel", "bot", "team", "teambot" }) do
		assert(modes[id], "лобби: нет круга " .. id)
	end
	assert(LobbyCastle.portal("home") and LobbyCastle.portal("trials") and LobbyCastle.portal("tutorial"), "лобби: нет портала замка, Коридора или учебного матча")
	for i, a in ipairs(spots) do
		for j = i + 1, #spots do
			assert((a.p - spots[j].p).Magnitude > a.r + spots[j].r, "лобби: круги пересекаются")
		end
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") and d.CanCollide and d.Name ~= "Floor" then
				local q = d.CFrame:PointToObjectSpace(a.p + Vector3.new(0, 3, 0))
				local dx, dy, dz = math.max(math.abs(q.X) - d.Size.X / 2, 0), math.max(math.abs(q.Y) - d.Size.Y / 2, 0), math.max(math.abs(q.Z) - d.Size.Z / 2, 0)
				assert(dx * dx + dy * dy + dz * dz > (a.r * 0.8) ^ 2, "лобби: в круге стоит " .. d.Name)
			end
		end
	end
	print("-- площадь: точка появления, 4 круга и 3 портала на месте")
	print(string.format("-- деталей в лобби: %d", #model:GetDescendants()))
end

if SCENARIO == "lobbyhd" then
	-- HD-модели площади на заготовках-коробках: каждая встаёт в свой габарит, детали уходят, столкновения и свет остаются
	local castle = require("LobbyCastle").build(workspace)
	require("QuestGoblin").build(castle)
	local before, solid, lights = 0, 0, 0
	local function count()
		local n, s, l = 0, 0, 0
		for _, d in ipairs(castle:GetDescendants()) do
			if d:IsA("BasePart") then
				n += 1
				s += d.CanCollide and 1 or 0
			elseif d:IsA("PointLight") or d:IsA("Fire") then
				l += 1
			end
		end
		return n, s, l
	end
	before, solid, lights = count()
	local store = Instance.new("Folder")
	store.Name = "HDModels"
	store.Parent = game:GetService("ServerStorage")
	local sites, names = {}, {}
	for _, d in ipairs(castle:GetDescendants()) do
		if d:IsA("Model") and d:GetAttribute("HD") then
			table.insert(sites, d)
			names[d:GetAttribute("HD")] = true
		end
	end
	local list = {}
	for name in pairs(names) do
		table.insert(list, name)
	end
	table.sort(list)
	for i, name in ipairs(list) do -- чужой размер, поворот и две детали, как у генератора
		local m = Instance.new("Model")
		m.Name = name
		m:SetAttribute("Yaw", (i % 4) * 90)
		for j = 0, 1 do
			local p = Instance.new("Part")
			p.Size = Vector3.new(3, 4, 5)
			p.CFrame = CFrame.new(j * 2, 50 + j * 4, 7) * CFrame.Angles(0, math.pi / 2, 0)
			p.Parent = m
		end
		m.Parent = store
	end
	local done, total = require("LobbyHD").apply(castle)
	assert(done == total and total == #sites, "HD лобби: встало " .. done .. " из " .. total)
	for _, site in ipairs(sites) do
		if site:GetAttribute("exact") then
			local frame, box = site:GetAttribute("Frame"), site:GetAttribute("Box")
			local lo, hi = Vector3.new(1, 1, 1) * 1e9, Vector3.new(1, 1, 1) * -1e9
			for _, p in ipairs(site:FindFirstChildOfClass("Model"):GetDescendants()) do
				for _, sx in ipairs({ -0.5, 0.5 }) do for _, sy in ipairs({ -0.5, 0.5 }) do for _, sz in ipairs({ -0.5, 0.5 }) do
					local q = frame:PointToObjectSpace(p.CFrame:PointToWorldSpace(Vector3.new(p.Size.X * sx, p.Size.Y * sy, p.Size.Z * sz)))
					lo = Vector3.new(math.min(lo.X, q.X), math.min(lo.Y, q.Y), math.min(lo.Z, q.Z))
					hi = Vector3.new(math.max(hi.X, q.X), math.max(hi.Y, q.Y), math.max(hi.Z, q.Z))
				end end end
			end
			assert((hi - lo - box).Magnitude < 0.05 and math.abs(lo.Y) < 0.05, "HD лобби: " .. site:GetAttribute("HD") .. " не в габарите")
		end
	end
	local n, s, l = count()
	assert(s == solid, "HD лобби: твёрдых было " .. solid .. ", стало " .. s)
	assert(l == lights, "HD лобби: пропал свет")
	print(string.format("-- HD лобби: %s; заготовок %d, деталей %d → %d", table.concat(list, ", "), total, before, n))
end

if SCENARIO == "lobbylife" then
	-- живность площади: настоящий клиентский скрипт LobbyLife на настоящей площади, часы идут вручную
	local clock = 1000
	os = setmetatable({ clock = function()
		return clock
	end }, { __index = os })
	local LobbyCastle = require("LobbyCastle")
	local castle = LobbyCastle.build(workspace)
	local C = LobbyCastle.CENTER
	local Life = require("LobbyLifeRules")
	local gate = castle:FindFirstChild("FarCastle"):GetAttribute("GateFrame")
	local holder = Instance.new("Model")
	holder.Name = "GateGuards"
	for slot = 1, 4 do
		local x, z = Life.guard(slot, Life.CYCLE - 1)
		local _, model = require("Visuals").buildResident("Kingdom", "Spear", 1, gate * CFrame.new(x, 0, z), holder)
		model:ScaleTo(Life.SCALE)
		model:SetAttribute("Slot", slot)
	end
	holder.Parent = castle
	local cam = Instance.new("Camera")
	cam.CFrame = CFrame.new(C + Vector3.new(-42, 8, 26))
	workspace.CurrentCamera = cam
	task.spawn = function(f, ...)
		coroutine.resume(coroutine.create(f), ...)
	end
	task.defer = function(f, ...)
		f(...)
	end
	local character = Instance.new("Model")
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.CFrame = CFrame.new(C + Vector3.new(60, 3, 60))
	root.Parent = character
	local hero = Instance.new("Player")
	hero.Character = character
	rawset(game:GetService("Players"), "__players", { hero })
	require("LobbyLife")
	local beat = game:GetService("RunService").Heartbeat
	local folder = workspace:FindFirstChild("LobbyLife")
	local function step(seconds)
		for _ = 1, math.floor(seconds * 30 + 0.5) do
			clock += 1 / 30
			beat:__fire(1 / 30)
		end
	end
	local function pigeons(minY, maxY) -- тела голубей по высоте от пола
		local list = {}
		for _, p in ipairs(folder:GetChildren()) do
			local at = p.CFrame.Position - C
			if p.Size.Z > 1.4 and p.Size.Z < 1.9 and p.Size.X < 1 and at.Y >= minY and at.Y <= maxY then
				table.insert(list, at)
			end
		end
		return list
	end
	local flying = RACE == "fly"
	step(3)
	assert(#pigeons(0, 3) == 12, "голуби не на площади: " .. #pigeons(0, 3))
	step(20) -- никого рядом: клюют и ходят, но никуда не улетают
	local calm = pigeons(0, 3)
	assert(#calm == 12, "голуби улетели без причины")
	for _, at in ipairs(calm) do
		assert(math.sqrt(at.X ^ 2 + at.Z ^ 2) < 68, "голубь ушёл с площади")
	end
	root.CFrame = CFrame.new(C + Vector3.new(calm[1].X, 3, calm[1].Z))
	step(flying and 0.75 or 2)
	assert(#pigeons(0, 3) < 12, "стая не испугалась игрока")
	if not flying then
		step(4)
		assert(#pigeons(20, 50) >= 5, "стая не села на стену")
		root.CFrame = CFrame.new(C + Vector3.new(60, 3, 60))
		step(26)
		assert(#pigeons(0, 3) == 12, "стая не вернулась: " .. #pigeons(0, 3))
		-- караул: в разгар смены створки открыты, приветствие на террасе
		step((Life.CYCLE - clock % Life.CYCLE) + 9.8)
		local opened = 0
		for _, d in ipairs(castle:FindFirstChild("FarCastle"):GetDescendants()) do
			if d:IsA("BasePart") and d:GetAttribute("Leaf") and gate:PointToObjectSpace(d.CFrame.Position).Z > 1.5 then
				opened += 1
			end
		end
		assert(opened >= 10, "ворота не открылись внутрь: " .. opened)
		for _, m in ipairs(holder:GetChildren()) do
			local at = gate:PointToObjectSpace(m.PrimaryPart.CFrame.Position)
			assert(at.Z < 0 and at.Z > -24 and math.abs(at.X) < 31, "страж не на террасе")
		end
		-- камера покажет ближайшую стаю
		local near = pigeons(0, 3)[1]
		print(string.format("-- стая у %.0f, %.0f", near.X, near.Z))
	end
	print("-- живность: голуби, караул и ворота в порядке")
end

if SCENARIO == "lobbyfolk" then
	-- жители площади: настоящий клиентский скрипт на фигурах-заглушках с костями; lobbyfolk@180 — показать момент 180 с
	local clock = 960
	os = setmetatable({ clock = function()
		return clock
	end }, { __index = os })
	local LobbyCastle = require("LobbyCastle")
	LobbyCastle.build(workspace)
	local C = LobbyCastle.CENTER
	local Rules = require("LobbyFolkRules")
	local out = Instance.new("Folder")
	out.Name = "FolkModels"
	out.Parent = game:GetService("ReplicatedStorage")
	local BONES = { Folk_Cat = { "Body", "Head", "Tail", "RightPaw" }, Folk_Dog = { "Body", "Head", "Jaw", "Tail", "RightFront", "LeftFront", "RightBack", "LeftBack" } }
	for name, shape in pairs(Rules.Shapes) do
		local m = Instance.new("Model")
		m.Name = name
		local p = Instance.new("Part")
		p.Name = "Mesh"
		p.Size = Vector3.new(table.unpack(shape.size))
		p.CFrame = CFrame.new(table.unpack(shape.center))
		p.Parent = m
		for _, b in ipairs(string.find(name, "Laundry") and {} or BONES[name] or { "Hips", "Spine", "Head", "RightArm", "RightForeArm", "LeftArm", "LeftForeArm", "RightLeg", "LeftLeg" }) do
			local bone = Instance.new("Bone")
			bone.Name = b
			bone.WorldCFrame = CFrame.new()
			bone.Parent = p
		end
		m.WorldPivot = CFrame.new()
		m.Parent = out
	end
	local cam = Instance.new("Camera")
	cam.CFrame = CFrame.new(C + Vector3.new(0, 20, -20))
	workspace.CurrentCamera = cam
	local character, root = Instance.new("Model"), Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Parent = character
	root.CFrame = CFrame.new(C + Vector3.new(-42, 3, 26))
	local hero = Instance.new("Player")
	hero.Character = character
	rawset(game:GetService("Players"), "__players", { hero })
	task.spawn = function(f, ...)
		coroutine.resume(coroutine.create(f), ...)
	end
	require("LobbyFolkClient")
	local beat = game:GetService("RunService").Heartbeat
	local folder = workspace:FindFirstChild("LobbyFolk")
	local function step(seconds)
		for _ = 1, math.floor(seconds * 30 + 0.5) do
			clock += 1 / 30
			beat:__fire(1 / 30)
		end
	end
	local function find(name)
		local m = assert(folder:FindFirstChild(name), "нет жителя " .. name)
		return m:GetPivot().Position - C, m
	end
	step(tonumber(RACE) or 5)
	for _, who in ipairs(Rules.Order) do
		local at = find(Rules.Cast[who].models[1])
		assert(at == at and at.Magnitude < 75, who .. " не на площади")
		assert(Rules.Cast[who].balcony and at.Y > 10 or at.Y > 0 and at.Y < 0.4, who .. " не на полу: " .. at.Y)
	end
	for _, m in ipairs(folder:GetDescendants()) do
		local owner = m
		while owner.Parent ~= folder do
			owner = owner.Parent
		end
		if m:IsA("Bone") then
			print("-- @F|bone|" .. owner.Name .. "|" .. m.Name .. "|" .. table.concat({ m.Transform:GetComponents() }, ","))
		elseif m:IsA("BasePart") then
			local cf = owner == m and m.CFrame or owner:GetPivot()
			print("-- @F|" .. (owner == m and "cloth" or "body") .. "|" .. owner.Name .. "|" .. tostring(m.Transparency) .. "|" .. m.Size.X .. "," .. m.Size.Y .. "," .. m.Size.Z .. "|" .. table.concat({ cf:GetComponents() }, ","))
		end
	end
	if not RACE then
		-- игрок встал на пути мельника: тот ждёт, потом идёт дальше
		local before = find("Folk_Miller")
		for _ = 1, 40 do
			step(1)
			local at = find("Folk_Miller")
			local moved = at - before
			before = at
			if moved.Magnitude > 3 then
				root.CFrame = CFrame.new(C + at + moved.Unit * 3 + Vector3.new(0, 3, 0))
				break
			end
		end
		local stop = find("Folk_Miller")
		step(3)
		assert((find("Folk_Miller") - stop).Magnitude < 1.5, "мельник идёт сквозь игрока")
		step(18) -- с запасом: рядом может быть остановка, где он стоит до 9 секунд
		assert((find("Folk_Miller") - stop).Magnitude > 2, "мельник застрял")
		-- собака подбегает к гостю
		root.CFrame = CFrame.new(C + find("Folk_Dog") + Vector3.new(5, 3, 0))
		step(1.5)
		assert((find("Folk_Dog") + C - root.CFrame.Position).Magnitude < 6.5, "собака не подошла")
		-- полный круг стирки и маршрутов без ошибок; собака обходит звонаря, а не идёт сквозь него
		root.CFrame = CFrame.new(C + Vector3.new(0, 3, 300))
		local close, dogWalked, was = math.huge, 0, find("Folk_Dog")
		for _ = 1, 2000 do
			step(0.1)
			local dog, boss = find("Folk_Dog"), find("Folk_Ringer")
			local way = dog - boss
			close = math.min(close, Vector3.new(way.X, 0, way.Z).Magnitude)
			dogWalked += (dog - was).Magnitude
			was = dog
		end
		assert(close > 2.1, "собака проходит сквозь звонаря: " .. close)
		assert(dogWalked > 60, "собака застряла: " .. dogWalked)
		-- шаблон кота пришёл без сетки: пустого кота на площади нет, а когда сетка доехала, он появляется
		local cat = out:FindFirstChild("Folk_Cat")
		local mesh = cat:FindFirstChild("Mesh")
		local spare = out:FindFirstChild("Pet_Cat")
		cat:SetAttribute("Pieces", 5)
		mesh.Parent, spare.Parent = nil, nil
		out.DescendantAdded:__fire(cat)
		step(3)
		assert(not folder:FindFirstChild("Folk_Cat"), "на площади пустая копия кота")
		mesh.Parent, spare.Parent = cat, out
		out.DescendantAdded:__fire(mesh)
		step(3)
		local _, back = find("Folk_Cat")
		assert(back:FindFirstChild("Mesh"), "кот не появился, когда доехала сетка")
		-- нет простыни: стирка идёт дальше без ошибок
		local sheet = out:FindFirstChild("Prop_LaundrySheet")
		sheet.Parent = nil
		out.DescendantAdded:__fire(cat)
		step(60)
		sheet.Parent = out
		out.DescendantAdded:__fire(sheet)
		step(3)
	end
	-- кассир и охрана: у каждой модели свои углы рук, у прежних (запасных) прежние
	if not RACE then
		local castle = workspace:FindFirstChild("LobbyCastle")
		local ARMS = { "RightArm", "RightForeArm", "LeftArm", "LeftForeArm" }
		local function dress(holder, name, inner)
			local m, p = Instance.new("Model"), Instance.new("Part")
			m.Name, p.Name, p.Size = inner, "Mesh", Vector3.new(4, 9, 3)
			m:SetAttribute("HDName", name)
			rawset(m, "GetBoundingBox", function() return p.CFrame, p.Size end) -- в заглушке его нет
			p.CFrame = (holder:GetAttribute("SellerFrame") or holder:GetAttribute("Frame")) * CFrame.new(0, 4.5, 0)
			p.Parent = m
			for _, b in ipairs({ "Head", "Jaw", "Spine", table.unpack(ARMS) }) do
				local bone = Instance.new("Bone")
				bone.Name, bone.WorldCFrame, bone.Parent = b, p.CFrame, p
				bone.TransformedWorldCFrame = p.CFrame
			end
			m.Parent = holder
			return p
		end
		local frames = game:GetService("RunService").RenderStepped
		local function arms(life, kind, holder, name, inner)
			local p = dress(holder, name, inner)
			root.CFrame = CFrame.new(C + Vector3.new(-42, 3, 26))
			cam.CFrame = CFrame.new(p.CFrame.Position + Vector3.new(-10, 5, 0))
			life()
			for _ = 1, 150 do
				clock += 1 / 30
				frames:__fire(1 / 30)
			end
			local key = {}
			for _, b in ipairs(ARMS) do
				local _, _, _, r0, _, _, _, r4, _, _, _, r8 = p:FindFirstChild(b).Transform:GetComponents()
				local turned = math.acos(math.clamp((r0 + r4 + r8 - 1) / 2, -1, 1)) -- на сколько повёрнута кость
				assert(turned == turned, kind .. " " .. name .. ": поворот не число")
				table.insert(key, turned)
			end
			assert(key[1] > 0.1 and key[3] > 0.1, kind .. " " .. name .. " не держит руки")
			p.Parent:Destroy()
			return key
		end
		local shop = castle:FindFirstChild("GoblinBank")
		for _, name in ipairs({ "Folk_Banker", "Goblin_Banker" }) do
			arms(function() require("GoblinLife") end, "кассир", shop, name, "Seller")
		end
		for _, guard in ipairs(castle:GetChildren()) do
			if guard.Name == "BankGuard" then
				local new, old = guard:GetAttribute("HDName"), guard:GetAttribute("Spare")
				local a = arms(function() require("OgreLife") end, "охранник", guard, new, "Ogre")
				guard:SetAttribute("HDName", old)
				local b = arms(function() require("OgreLife") end, "охранник", guard, old, "Ogre")
				guard:SetAttribute("HDName", new)
				assert(math.abs(a[1] - b[1]) + math.abs(a[3] - b[3]) > 0.05, new .. " стоит в позе прежней модели")
			end
		end
		print("-- кассир и охрана живут")
	end
	print("-- жители площади живут")
end

__DUMP()
if SCENARIO == "ui" then
	-- Окна интерфейса на маленьком экране телефона и на компьютере: всё ли помещается на экран,
	-- достаёт ли палец (кнопки от 44–48 пикселей) и не налезают ли друг на друга постоянные панели.
	-- Раскладку считаем сами по Size, Position, AnchorPoint и UIScale, как это делает Roblox.
	task.spawn = function(f, ...)
		local ok, why = coroutine.resume(coroutine.create(f), ...) -- бесконечные циклы скриптов засыпают на первом task.wait
		if not ok then
			print("-- ui: НЕТ фоновая задача упала: " .. tostring(why))
		end
	end
	task.wait = function()
		if coroutine.isyieldable() then
			coroutine.yield()
		end
	end
	task.delay = function() end

	local RS = game:GetService("ReplicatedStorage")
	local function folder(name, parent, kids)
		local f = Instance.new("Folder")
		f.Name = name
		f.Parent = parent
		for _, k in ipairs(kids or {}) do
			local r = Instance.new("RemoteEvent")
			r.Name = k
			r.Parent = f
		end
		return f
	end
	folder("Shared", RS)
	local battle = folder("BattleRemotes", RS, { "State", "ArmyChoice", "NewMatch", "ChooseRace", "Lobby", "LeaveCannon", "Intel", "Horn", "Fx" })
	folder("HeroRemotes", RS, { "Skill", "ChooseClass", "Shop", "Action" })
	folder("HomeBaseRemotes", RS, { "Request" })
	folder("TutorialRemotes", RS, { "Tutorial" })
	local profileRemotes = folder("ProfileRemotes", RS, { "Snapshot", "SetSetting", "MatchReward", "ClaimReward" })
	folder("CosmeticsRemotes", RS, { "Equip", "Emote" })
	folder("LobbyShopRemotes", RS, { "Request" })

	local UIS = game:GetService("UserInputService")
	local localPlayer = Instance.new("Player")
	local pg = Instance.new("PlayerGui")
	pg.Name = "PlayerGui"
	pg.Parent = localPlayer
	game:GetService("Players").LocalPlayer = localPlayer

	local W, H = 640, 300
	local graphicsPicked = false
	local function setScreen(w, h, touch)
		W, H = w, h
		UIS.TouchEnabled = touch
		UIS.KeyboardEnabled = not touch
		UIS.MouseEnabled = not touch
		workspace.CurrentCamera = { ViewportSize = Vector2.new(w, h), CFrame = CFrame.new() }
		for _, g in ipairs(pg:GetChildren()) do
			if g.ClassName == "ScreenGui" then
				g.AbsoluteSize = Vector2.new(w, h)
			end
		end
	end

	local function rect(obj)
		local parent = obj.Parent
		local px, py, pw, ph, ps
		if parent.ClassName == "ScreenGui" then
			px, py, pw, ph, ps = 0, 0, W, H, 1
		else
			px, py, pw, ph, ps = rect(parent)
		end
		local own = obj:FindFirstChildOfClass("UIScale")
		local s = own and own.Scale or 1
		local S, P = obj.Size, obj.Position or UDim2.new()
		local A = obj.AnchorPoint or Vector2.zero
		local w = (S.X.Scale * pw + S.X.Offset * ps) * s
		local h = (S.Y.Scale * ph + S.Y.Offset * ps) * s
		local x = px + P.X.Scale * pw + P.X.Offset * ps - A.X * w
		local y = py + P.Y.Scale * ph + P.Y.Offset * ps - A.Y * h
		return x, y, w, h, ps * s
	end
	local function shown(obj)
		local o = obj
		while o and o.ClassName ~= "ScreenGui" do
			if o.Visible == false then
				return false
			end
			o = o.Parent
		end
		return true
	end
	local function find(guiName, name)
		local g = pg:FindFirstChild(guiName)
		assert(g, "нет интерфейса " .. guiName)
		for _, d in ipairs(g:GetDescendants()) do
			if d.Name == name then
				return d
			end
		end
		error("нет элемента " .. guiName .. "." .. name)
	end

	local problems = {}
	local function bad(msg)
		table.insert(problems, string.format("%d×%d: %s", W, H, msg))
	end
	do -- заглушка не считает место на экране: описание узнаёт его отсюда
		local Tip = require("HintTip")
		local show = Tip.show
		Tip.show = function(target, ...)
			local x, y, w, h = rect(target)
			target.AbsolutePosition, target.AbsoluteSize = Vector2.new(x, y), Vector2.new(w, h)
			if target.Parent.ClassName ~= "ScreenGui" then -- описание шкалы армии встаёт рядом со всем рядом
				x, y, w, h = rect(target.Parent)
				target.Parent.AbsolutePosition, target.Parent.AbsoluteSize = Vector2.new(x, y), Vector2.new(w, h)
			end
			return show(target, ...)
		end
	end
	local function inside(obj, label)
		if not shown(obj) then
			return
		end
		local x, y, w, h = rect(obj)
		if x < -0.5 or y < -0.5 or x + w > W + 0.5 or y + h > H + 0.5 then
			bad(string.format("%s выходит за экран (%d,%d %d×%d)", label, x, y, w, h))
		end
	end
	-- на компьютере справа вверху список игроков Roblox: он выше окон и забирает нажатия. Кнопка окна под ним живёт,
	-- только если окно список спрятало (CoreCorner). Ширина (примерная) со столбцами «Печати» и «Победы», высота
	-- на шестерых. Считаем закрытой кнопку, у которой под списком середина
	local LIST_W, LIST_H = 330, 240
	local touchScreen = false -- на сенсорном экране любая кнопка не меньше 44
	local function finger(obj, label, minSide)
		-- 640×264 и 544×280 ниже любого настоящего телефона: там окна сжаты, хватает прежнего предела
		minSide = touchScreen and math.max(minSide, 44) or minSide
		if not shown(obj) then
			return
		end
		local x, y, w, h = rect(obj)
		if not touchScreen and W >= 1000 and x + w / 2 > W - LIST_W and y < LIST_H and not require("CoreCorner").held("PlayerList") then
			bad(label .. " закрыта списком игроков Roblox")
		end
		if math.min(w, h) < minSide - 0.5 then
			bad(string.format("%s мала для пальца: %d×%d (нужно от %d)", label, w, h, minSide))
		end
	end
	local function round(o)
		local c = o:FindFirstChildOfClass("UICorner")
		local arc = o.Name == "Health" or o.Name == "Mana" -- на сенсорном экране это дуги вокруг «Удара»
		return (arc or c ~= nil and c.CornerRadius.Scale >= 0.5) and o.Size.X.Offset == o.Size.Y.Offset
	end
	local function apart(list)
		for i = 1, #list do
			for j = i + 1, #list do
				local a, b = list[i], list[j]
				if shown(a[1]) and shown(b[1]) then
					local ax, ay, aw, ah = rect(a[1])
					local bx, by, bw, bh = rect(b[1])
					local over = ax < bx + bw - 0.5 and bx < ax + aw - 0.5 and ay < by + bh - 0.5 and by < ay + ah - 0.5
					if over and round(a[1]) and round(b[1]) then -- два круга: углы их рамок могут зайти друг на друга
						local far = (Vector2.new(ax + aw / 2, ay + ah / 2) - Vector2.new(bx + bw / 2, by + bh / 2)).Magnitude
						over = far < (aw + bw) / 2 - 0.5 and far > 1 -- одна дуга внутри другой: так и задумано
					end
					if over then
						bad(a[2] .. " налезает на " .. b[2])
					end
				end
			end
		end
	end
	-- кнопки боя Roblox и наши («Удар», «Зелье», «В казну», прыжок) — справа внизу, места из UiFit
	local zoneGui = Instance.new("ScreenGui")
	zoneGui.Parent = Instance.new("Folder")
	local UiFitRules = require("UiFit")
	-- Пустое тёмное окно: видимая плотная рамка от 80×30 без единой надписи внутри (мини-карта и график не в счёт)
	local function emptyPanels(when)
		for _, g in ipairs(pg:GetChildren()) do
			if g.ClassName == "ScreenGui" and g.Enabled ~= false and g.Name ~= "BattleMap" and g.Name ~= "BattleMapBig" then
				for _, d in ipairs(g:GetDescendants()) do
					if (d.ClassName == "Frame" or d.ClassName == "TextLabel" or d.ClassName == "TextButton") and shown(d)
						and (d.BackgroundTransparency or 0) < 0.5 then
						local _, _, w, h = rect(d)
						if w >= 80 and h >= 30 and d.Parent.Name ~= "Level" and d.Name ~= "Strip" then -- жидкость в шаре уровня и полоса под названием — не окна
							local text = (d.ClassName ~= "Frame" and d.Text ~= "") and d.Text or nil
							for _, c in ipairs(d:GetDescendants()) do
								if not text and (c.ClassName == "TextLabel" or c.ClassName == "TextButton") and shown(c) and c.Text ~= "" then
									text = c.Text
								elseif not text and (c.ClassName == "ViewportFrame" or c.Name == "Film") and shown(c) then
									text = "сценка" -- окно не пустое: в нём живая картинка
								end
							end
							if not text then
								bad(string.format("%s: пустое тёмное окно %s.%s %d×%d", when, g.Name, d.Name, w, h))
							end
						end
					end
				end
			end
		end
	end

	-- кнопки боя на текущем размере экрана (UiFit.touchLayout: телефон или планшет)
	local casButtons = {}
	local function buildCas()
		for _, b in ipairs(casButtons) do
			b[1]:Destroy()
		end
		table.clear(casButtons)
		local layout = UiFitRules.touchLayout(zoneGui)
		for _, item in ipairs({ { "HeroAttack", "«Удар»" }, { "HeroUlt", "ультимейт" }, { "HeroPotion", "«Зелье»" }, { "jump", "прыжок Roblox" } }) do
			local b = layout[item[1]]
			local f = Instance.new("Frame")
			f.Size, f.Position = UDim2.fromOffset(b.size, b.size), UDim2.new(1, b.x, 1, b.y)
			local round = Instance.new("UICorner")
			round.CornerRadius, round.Parent = UDim.new(0.5, 0), f
			f.Parent = zoneGui
			table.insert(casButtons, { f, item[2] })
		end
	end

	setScreen(640, 300, true)
	localPlayer:SetAttribute("Shards", 99)
	-- зоны старта в замке-лобби (Visuals/LobbyCastle) и герой, которого ставим в круг
	local zoneAt = {}
	local lateZone, zonesFolder
	do
		local castle = Instance.new("Model")
		castle.Name = "LobbyCastle"
		local zones = Instance.new("Folder")
		zones.Name = "Zones"
		zones.Parent = castle
		for i, id in ipairs({ "team", "teambot", "duel", "bot" }) do
			local z = Instance.new("Part")
			z.Name = "LobbyZone"
			z.CFrame = CFrame.new(1500 + i * 30, 60, 0)
			z:SetAttribute("Mode", id)
			z:SetAttribute("Radius", 6)
			z.Parent = zones
			zoneAt[id] = Vector3.new(1500 + i * 30, 61, 0)
		end
		castle.Parent = workspace
		lateZone = zones:GetChildren()[3] -- «1 на 1» подгрузится позже остальных
		lateZone.Parent = nil
		zonesFolder = zones
		local character = Instance.new("Model")
		character.Name = "Hero"
		local root = Instance.new("Part")
		root.Name = "HumanoidRootPart"
		root.CFrame = CFrame.new(1400, 61, 0)
		root.Parent = character
		character.Parent = workspace
		localPlayer.Character = character
	end
	local heartbeat = game:GetService("RunService").Heartbeat
	local function standIn(mode)
		local root = localPlayer.Character:FindFirstChild("HumanoidRootPart")
		root.CFrame = CFrame.new(mode and zoneAt[mode] or Vector3.new(1400, 61, 0))
		heartbeat:__fire(1)
	end
	require("LiteMode")
	require("DraftUI")
	require("SkillsUI")
	local skillFx = workspace:FindFirstChild("SkillFx") or Instance.new("Folder")
	skillFx.Name, skillFx.Parent = "SkillFx", workspace
	require("GameFX")
	do -- граница зоны способности: кольцо цвета эффектов класса, без неона (на свету он выцветает в белый)
		local pal, camera = require("SkillShow").PAL, workspace.CurrentCamera
		workspace.CurrentCamera = { CFrame = CFrame.new(0, 20, 0), WorldToViewportPoint = function()
			return Vector3.zero, true
		end }
		for tag, want in pairs({ ["rogue.Q.B"] = pal.rogue.main, ["necro.Q.B"] = pal.necro.main }) do
			local old = {}
			for _, d in ipairs(workspace:GetDescendants()) do
				old[d] = true
			end
			local zone = Instance.new("Part")
			zone.Shape, zone.Size, zone.Color = Enum.PartType.Cylinder, Vector3.new(0.3, 24, 24), Color3.fromRGB(150, 120, 255)
			zone.CFrame = CFrame.new((workspace.CurrentCamera.CFrame * CFrame.new(0, 0, -20)).Position)
			zone:SetAttribute("Fx", tag)
			zone.Parent = skillFx
			skillFx.ChildAdded:__fire(zone)
			local edges = 0
			for _, d in ipairs(workspace:GetDescendants()) do
				if not old[d] and d ~= zone and d:IsA("BasePart") then
					edges += 1
					if d.Color ~= want or d.Material ~= Enum.Material.SmoothPlastic or d.Transparency > 0.5 then
						error("граница зоны " .. tag .. " не цвета класса или плохо видна")
					end
					d:Destroy()
				end
			end
			if edges < 16 then
				error("граница зоны " .. tag .. " не нарисована: отрезков " .. edges)
			end
			zone:Destroy()
		end
		do -- у мага вместо брусков тлеет разряд: SkillShow рисует его у Скачка и Искажения, GameFX у остальных зон
			local Fx, edgeTex = require("StrikeFx"), require("BlazeTex").FxMage_Edge
			local function glowing()
				Fx.step(os.clock() + 0.2)
				local n = 0
				for _, b in ipairs(workspace:FindFirstChild("StrikeFx"):GetChildren()) do
					n += b.ClassName == "Beam" and b.Enabled and b.Texture == edgeTex and 1 or 0
				end
				Fx.step(os.clock() + 60)
				return n
			end
			for tag, draws in pairs({ ["mage.W.C"] = true, ["mage.Q.A"] = false }) do
				local zone = Instance.new("Part")
				zone.Shape, zone.Size = Enum.PartType.Cylinder, Vector3.new(0.3, 24, 24)
				zone:SetAttribute("Fx", tag)
				zone.Parent = skillFx
				skillFx.ChildAdded:__fire(zone)
				local n = glowing()
				if draws and n < 8 or not draws and n > 0 then
					error("граница зоны " .. tag .. ": отрезков разряда " .. n)
				end
				zone:Destroy()
			end
			require("SkillShow").play("mage.Q.A", { center = Vector3.new(0, 0, 0), r = 6 })
			local n = glowing()
			if n < 8 then
				error("Скачок не показал границу: отрезков " .. n)
			end
		end
		workspace.CurrentCamera = camera
	end
	require("ShopUI")
	require("LaneDefenseUI")
	require("HornUI")
	do -- занятая пушка: «Спуститься» видит только сам стрелок, напарник видит «Занято»
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "Cannon"
		prompt.ActionText = "Подняться к пушке"
		prompt.MaxActivationDistance = 9
		prompt:SetAttribute("Side", 1)
		prompt.Parent = workspace
		local hadId, hadSide = localPlayer.UserId, localPlayer:GetAttribute("MatchSide")
		localPlayer.UserId = hadId or 77
		localPlayer:SetAttribute("MatchSide", 1 - (hadSide or 0)) -- смена стороны заставляет окно перечитать кнопки
		localPlayer:SetAttribute("MatchSide", 1)
		prompt.ActionText = "Занято"
		prompt:SetAttribute("GunnerId", localPlayer.UserId + 1)
		assert(prompt.ActionText == "Занято", "напарник у занятой пушки не видит «Занято»")
		prompt:SetAttribute("GunnerId", localPlayer.UserId)
		assert(prompt.ActionText == "Спуститься", "стрелок не видит «Спуститься»")
		prompt:SetAttribute("GunnerId", nil) -- порядок как в LaneDefense.release
		prompt.ActionText = "Сесть за пушку"
		assert(prompt.ActionText == "Сесть за пушку", "кнопка свободной пушки осталась за прежним стрелком")
		prompt:Destroy()
		localPlayer.UserId = hadId
		localPlayer:SetAttribute("MatchSide", hadSide)
	end
	require("BattleMap")
	require("HomeBaseUI")
	require("TutorialUI")
	require("IntroUI")
	require("MatchRewardUI")
	do -- наборы ещё не продаются (номера 0), но вкладку проверяем так, будто номера вписаны
		local products = require("ShopProducts")
		products.set_arena, products.set_base, products.set_all = 9101, 9102, 9103
		products.seals_100, products.seals_500, products.seals_1500 = 9104, 9105, 9106
		rawset(game:GetService("MarketplaceService"), "GetProductInfo", function(_, id)
			return { PriceInRobux = ({ [9101] = 199, [9102] = 249, [9103] = 499, [9104] = 49, [9105] = 199, [9106] = 559 })[id] }
		end)
	end
	require("CollectionUI")
	localPlayer:SetAttribute("TestAllowed", true) -- в «Бустах» видна строка тестового режима
	require("LobbyShopUI")
	require("HomeQuestUI")
	do -- список игроков Roblox: прячет первое открытое окно, возвращает последнее закрытое, выключенный экран не в счёт
		local Corner = require("CoreCorner")
		local layer, frames = Instance.new("ScreenGui"), {}
		layer.Enabled = true
		for i = 1, 2 do
			frames[i] = Instance.new("Frame")
			frames[i].Visible, frames[i].Parent = false, layer
			Corner.follow(frames[i])
		end
		local function expect(want, when)
			if Corner.held("PlayerList") ~= want then
				bad("список игроков Roblox: " .. when)
			end
		end
		expect(false, "спрятан, хотя окон нет")
		frames[1].Visible, frames[2].Visible = true, true
		expect(true, "не спрятан под окном")
		frames[1].Visible = false
		expect(true, "вернулся, хотя второе окно открыто")
		layer.Enabled = false
		expect(false, "не вернулся, когда экран выключен")
		layer.Enabled = true
		expect(true, "не спрятан, когда экран снова включён")
		frames[2].Visible = false
		expect(false, "не вернулся после закрытия окон")
	end
	require("ArchitectUI")
	require("HomePlay")
	require("HomeWorkers")
	task.spawn(function() require("HomePlots") end)
	require("StatsUI")
	-- профиль игрока для коллекции: часть наград открыта, нашивка надета
	local Schema = require("ProfileSchema")
	local plainOs = os -- часы без сдвига: проверки урока переводят их вперёд, и за 15 экранов набегает час
	local fakeProfile = Schema.defaults()
	fakeProfile.currencies.seals = 250
	fakeProfile.unlocks.badges.rookie = true
	fakeProfile.unlocks.emotes.wave = true
	fakeProfile.unlocks.banners.Midnight = true
	fakeProfile.equipped.badge = "rookie"
	-- статистика: несколько матчей разных режимов, самая длинная раса в любимых
	do
		local PlayerStats = require("PlayerStats")
		for _, g in ipairs({
			{ "win", { mode = "bot", difficulty = "hard", race = "Temple", class = "necro", gold = 12400, camps = 14, towers = 4, armyLevel = 12, seconds = 3725 } },
			{ "lose", { mode = "team", race = "Temple", class = "necro", gold = 900, camps = 3, towers = 0, armyLevel = 4, seconds = 1500 } },
			{ "draw", { mode = "tutorial", difficulty = "tutorial", race = "Kingdom", class = "mage", gold = 300, camps = 2, towers = 1, armyLevel = 3, seconds = 700 } },
		}) do
			fakeProfile.stats.matches += 1
			PlayerStats.record(fakeProfile, g[1], g[2])
		end
	end
	profileRemotes.Snapshot.OnClientEvent:__fire({ profile = fakeProfile, status = "ok" })

	local State = battle.State.OnClientEvent
	local function lobbyState()
		localPlayer:SetAttribute("MatchSide", nil)
		localPlayer:SetAttribute("Gunner", nil)
		State:__fire({ phase = "ended" })
		battle.Lobby.OnClientEvent:__fire({ status = "idle", online = 2, waitingPvp = 1, arena = "Аня против бота" })
	end
	-- карточка первого шага квеста в лобби: на экране и ни на чём не лежит
	local function lobbyCard(when, list)
		local castle = workspace:FindFirstChild("LobbyCastle")
		local g, feet = Instance.new("Model"), Instance.new("Part")
		g.Name, feet.Name, feet.CFrame = "QuestGoblin", "Counter", CFrame.new(1500, 60, 0)
		feet.Parent, g.Parent = g, castle or workspace
		local made = nil
		if not castle then
			made = Instance.new("Model")
			made.Name, made.Parent, g.Parent = "LobbyCastle", workspace, made
		end
		local was = localPlayer:GetAttribute("TutorialDone")
		localPlayer:SetAttribute("TutorialDone", true)
		local root = localPlayer.Character:FindFirstChild("HumanoidRootPart")
		localPlayer.Character.PrimaryPart = root
		heartbeat:__fire(1)
		local card = find("HomeQuestCard", "Step")
		if not shown(card) and not shown(find("BattleUI", "Status")) then
			bad("нет карточки квеста: " .. when)
		end
		inside(card, "карточка квеста, " .. when)
		for _, p in ipairs(list) do
			apart({ { card, "карточка квеста, " .. when .. "," }, p })
		end
		g:Destroy()
		if made then
			made:Destroy()
		end
		localPlayer:SetAttribute("TutorialDone", was)
		heartbeat:__fire(1)
	end
	local function matchState()
		localPlayer:SetAttribute("MatchSide", 1)
		localPlayer:SetAttribute("Gunner", 2)
		State:__fire({ phase = "battle", turn = 2, maxTurns = 7, side = 1, timeLeft = 30, wave = 1, waves = 4,
			myHp = 900, myMaxHp = 1000, enemyHp = 800, enemyMaxHp = 1000, message = "",
			myTowers = { 1, 0.5, 0 }, enemyTowers = { 1, 1, 0.2 },
			army = { level = 3, power = 1.1, treasury = 40, nextPrice = 120,
				choice = { level = 3, timeLeft = 10, options = { { name = "Копейщик", note = "крепкий" }, { name = "Лучник" } } } } })
	end

	-- вошли в матч, а первого состояния боя ещё нет (идёт заставка): кнопок лобби на экране уже нет
	do
		lobbyState()
		local friends = find("BattleUI", "LobbyFriendsButton")
		if not shown(friends) then
			bad("«Друзья» не видна в лобби")
		end
		localPlayer:SetAttribute("MatchSide", 1)
		if shown(friends) then
			bad("«Друзья» из лобби лежит на экране боя до первого состояния матча")
		end
		localPlayer:SetAttribute("MatchSide", nil)
		if not shown(friends) then
			bad("«Друзья» не вернулась после матча")
		end
	end
	-- последний размер снова телефон: раскладка должна перестроиться, если телефон включили уже в игре
	-- (эмуляция в Studio): после компьютера всё встаёт по-телефонному без перезапуска
	-- 544×280 — телефон 640×360 в эмуляции Studio после полосы Roblox и вырезов экрана по бокам
	-- круг «1 на 1» подгрузился позже других: меню в нём всё равно открывается (отчёт dot 152)
	do
		standIn("team")
		lateZone.Parent = zonesFolder
		local realOs, later = os, os.clock() + 2
		os = setmetatable({ clock = function() return later end }, { __index = realOs })
		standIn("duel")
		os = realOs
		if localPlayer:GetAttribute("LobbyPanel") ~= "zone" then
			print("-- ЗАМЕЧАНИЕ: в поздно подгруженном круге меню не открылось")
			error("поздний круг лобби")
		end
		standIn(nil)
	end
	-- помещается ли надпись целиком: строки считаем по словам, буква шрифта — около 0.62 его размера
	local function textFits(d, where, letter)
		local _, _, w, h, k = rect(d)
		w, h = w / k, h / k
		local perLine, lines = math.max(1, w / (d.TextSize * (letter or 0.62))), 0
		for part in string.gmatch(d.Text, "[^\n]+") do
			local used = math.huge
			for word in string.gmatch(part, "%S+") do
				local n = utf8.len(word) or #word
				if used + 1 + n > perLine then
					lines, used = lines + 1, n
				else
					used += 1 + n
				end
			end
		end
		if lines * d.TextSize * 1.15 > h + 1 then
			bad(string.format("%s: текст не помещается (%d строк) «%s»", where, lines, d.Text))
		end
	end
	local sizes = { { 640, 300, true }, { 640, 264, true }, { 544, 280, true }, { 568, 262, true }, { 800, 300, true }, { 740, 330, true }, { 640, 324, true },
		{ 768, 576, true }, { 800, 600, true }, { 800, 600, false }, { 1180, 820, true }, { 1024, 700, false }, { 1280, 660, false }, { 640, 324, true }, { 1024, 710, true }, { 928, 710, true } }
	for _, sz in ipairs(sizes) do
		setScreen(sz[1], sz[2], sz[3])
		buildCas()
		local compact = sz[2] < 480 or sz[1] < 900
		local touch = sz[3]
		touchScreen = touch and sz[2] >= 300

		-- Лобби чистое: ни выбора замка, ни режимов, ни класса. Внизу «Мой замок», «Инвентарь», «Друзья»,
		-- (и «Графика»): на экране, под палец, не налезают друг на друга
		standIn(nil)
		lobbyState()
		for _, hidden in ipairs({ { "BattleUI", "RacePanel", "выбор замка" }, { "BattleUI", "SearchButton", "«Найти бой»" },
			{ "SkillsUI", "ClassButton", "кнопка класса" } }) do
			if shown(find(hidden[1], hidden[2])) then
				bad(hidden[3] .. " виден в чистом лобби")
			end
		end
		local bottom = {
			{ find("HomeBaseUI", "HomeButton"), "«Мой замок»" }, { find("HomeBaseUI", "LobbyCollectionButton"), "«Инвентарь» в лобби" },
			{ find("BattleUI", "LobbyFriendsButton"), "«Друзья» в лобби" },
			{ find("LiteModeGui", "Toggle"), "кнопка графики" },
		}
		for k, p in ipairs(bottom) do
			if k <= 3 and not shown(p[1]) then
				bad(p[2] .. " не видна в лобби")
			end
			inside(p[1], p[2])
			if compact and k <= 3 then
				finger(p[1], p[2], 44)
			end
		end
		if touch then
			table.insert(bottom, 4, casButtons[4]) -- прыжок Roblox: на него ничего не ложится
		end
		apart(bottom)
		do
			local list = table.clone(bottom)
			for _, n in ipairs({ "Status", "PrepareButton" }) do
				table.insert(list, { find("BattleUI", n), n })
			end
			lobbyCard("лобби", list)
		end
		-- Первый вход: три слайда во весь экран, каждый листают сами, последний открывает лобби и не возвращается
		do
			local front, back = localPlayer.PlayerGui:FindFirstChild("IntroUI"), localPlayer.PlayerGui:FindFirstChild("IntroBack")
			front.Enabled, back.Enabled = true, true
			local Intro = require("Intro")
			local names = { "Title", "Step1", "Step2", "Step3", "Next", "Back", "Mark1", "Mark2", "Mark3" }
			for n, slide in ipairs(Intro.Slides) do
				if find("IntroUI", "Title").Text ~= slide.title then
					bad("слайд " .. n .. ": не тот заголовок")
				end
				local parts = {}
				for _, name in ipairs(names) do
					local g = find("IntroUI", name)
					if name ~= "Back" and not shown(g) then
						bad("слайд " .. n .. ": не видно " .. name)
					end
					if shown(g) then
						inside(g, "слайд " .. name)
						table.insert(parts, { g, "слайд " .. name })
					end
				end
				apart(parts)
				finger(find("IntroUI", "Next"), "слайд: дальше", 44)
				if n < #Intro.Slides then
					find("IntroUI", "Next").MouseButton1Click:__fire()
				end
			end
			find("IntroUI", "Back").MouseButton1Click:__fire()
			find("IntroUI", "Back").MouseButton1Click:__fire()
			-- матч начался при открытых слайдах: они уходят, а в лобби возвращаются; после последнего не возвращаются
			front.Enabled, back.Enabled = false, false
			if not localPlayer:GetAttribute("IntroFinished") then
				localPlayer:SetAttribute("IntroSeen", false)
				assert(front.Enabled and back.Enabled, "ui: слайды не открылись")
				find("IntroUI", "Next").MouseButton1Click:__fire()
				for _, place in ipairs({ "MatchSide", "InHomeBase", "InTrials" }) do
					localPlayer:SetAttribute(place, 1)
					assert(not front.Enabled and not back.Enabled, "ui: слайды остались поверх, " .. place)
					localPlayer:SetAttribute(place, nil)
					assert(front.Enabled and back.Enabled, "ui: слайды не вернулись, " .. place)
					assert(find("IntroUI", "Title").Text == Intro.Slides[2].title, "ui: слайды вернулись не с того места")
				end
				find("IntroUI", "Next").MouseButton1Click:__fire()
				find("IntroUI", "Next").MouseButton1Click:__fire()
				localPlayer:SetAttribute("MatchSide", 1)
				localPlayer:SetAttribute("MatchSide", nil)
				assert(not front.Enabled, "ui: досмотренные слайды показались снова")
				print("-- слайды: уходят на время боя, замка и Коридора, возвращаются на тот же слайд")
				find("IntroUI", "Back").MouseButton1Click:__fire()
				find("IntroUI", "Back").MouseButton1Click:__fire()
			end
			front.Enabled, back.Enabled = false, false
		end

		-- На Арене SkillsUI спрятан целиком (HomeBaseRules.LobbyGuis), а здоровье героя видно (Studio, b3c5d36)
		do
			local LP = localPlayer
			local bar = find("SkillsUI", "Health")
			local host = LP.PlayerGui:FindFirstChild("HeroHealth")
			LP:SetAttribute("InTrials", true)
			local away = require("HomeBaseRules").LobbyGuis
			local alive = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid") ~= nil -- на первом экране герой ещё не появился
			if bar.Parent ~= host or not host.Enabled or alive and not shown(bar) or table.find(away, host.Name) then
				bad("Арена: здоровья героя не видно")
			end
			inside(bar, "здоровье на Арене")
			if not require("UiFit").isTouch() then
				local x, y, w, h = rect(bar)
				if math.abs(x + (w + 46) / 2 - W / 2) > 1 or y + h > H - 90 then
					bad(string.format("Арена: здоровье не по центру над подсказкой (%d,%d)", x, y))
				end
			end
			for _, a in ipairs({ { "BossIntro", true }, { "TrialBusy", "pad" } }) do
				LP:SetAttribute(a[1], a[2])
				if host.Enabled then
					bad("Арена: здоровье поверх, " .. a[1])
				end
				LP:SetAttribute(a[1], nil)
			end
			LP:SetAttribute("MatchSide", 1)
			if bar.Parent.Name ~= "SkillsUI" or host.Enabled then
				bad("Арена: в матче здоровье не вернулось на панель героя")
			end
			LP:SetAttribute("MatchSide", nil)
			LP:SetAttribute("InTrials", nil)
			if bar.Parent.Name ~= "SkillsUI" or host.Enabled then
				bad("Арена: после выхода здоровье осталось")
			end
		end

		-- Встал в круг «1 на 1»: выбор замка, класс, «Найти бой», «Позвать друга», закрыть
		-- лавка торговца открыта, игрок дошёл до круга: окна закрываются и не лежат поверх выбора замка
		for _, name in ipairs({ "Collection", "Stats", "LobbyShop" }) do
			local g = localPlayer.PlayerGui:FindFirstChild(name)
			g.Enabled = true
		end
		standIn("duel")
		for _, name in ipairs({ "Collection", "Stats", "LobbyShop" }) do
			assert(not localPlayer.PlayerGui:FindFirstChild(name).Enabled, "ui: окно " .. name .. " осталось поверх выбора замка в круге")
		end
		local modeParts = {
			{ find("BattleUI", "RacePanel"), "выбор замка" }, { find("BattleUI", "SearchButton"), "«Найти бой»" },
			{ find("BattleUI", "FriendsButton"), "«Позвать друга»" }, { find("SkillsUI", "ClassButton"), "кнопка класса" },
			{ find("HomeBaseUI", "HomeButton"), "«Мой замок»" },
		}
		for k, p in ipairs(modeParts) do
			if not shown(p[1]) then
				bad(p[2] .. " не видна в круге «1 на 1»")
			end
			inside(p[1], p[2])
			if compact and k >= 2 then
				finger(p[1], p[2], k == 3 and 36 or 44)
			end
		end
		apart(modeParts)
		if touch and shown(find("BattleUI", "LobbyFriendsButton")) then
			apart({ modeParts[3], { find("BattleUI", "LobbyFriendsButton"), "«Друзья» в лобби" }, { find("SkillsUI", "ClassButton"), "«Класс»" } })
		end
		inside(find("BattleUI", "ClosePanel"), "закрыть панель")
		finger(find("BattleUI", "ClosePanel"), "закрыть панель", compact and 30 or 36)
		-- закрыли крестиком, стоя в круге: «Подготовка» возвращает панель
		do
			local prepare = find("BattleUI", "PrepareButton")
			if shown(prepare) then
				bad("«Подготовка» видна при открытой панели")
			end
			find("BattleUI", "ClosePanel").MouseButton1Click:__fire()
			if not shown(prepare) or shown(find("BattleUI", "RacePanel")) then
				bad("после закрытия панели нет «Подготовки»")
			end
			inside(prepare, "«Подготовка»")
			finger(prepare, "«Подготовка»", 44)
			apart({ { prepare, "«Подготовка»" }, { find("BattleUI", "Status"), "строка состояния" }, bottom[1], bottom[2], bottom[3], bottom[4], bottom[5] })
			prepare.MouseButton1Click:__fire()
			if shown(prepare) or not shown(find("BattleUI", "RacePanel")) then
				bad("«Подготовка» не вернула панель")
			end
		end
		-- круг против бота: появляется сложность
		standIn("bot")
		local diff = find("BattleUI", "Difficulty")
		if not shown(diff) then
			bad("в круге «1 против бота» нет сложности")
		end
		inside(diff, "сложность")
		-- урок не пройден — предложен лёгкий бот, пройден — обычный; свой выбор игрока не трогаем
		do
			local was = localPlayer:GetAttribute("TutorialDone")
			local function chosen(id, what)
				if find("BattleUI", "Difficulty_" .. id).BackgroundColor3 ~= find("BattleUI", "SearchButton").BackgroundColor3 then
					bad(what)
				end
			end
			local normal, stats = require("Config").Bot.default, fakeProfile.stats
			local function profile(wins, lessons, status)
				fakeProfile.stats = table.clone(stats)
				fakeProfile.stats.byMode = { bot = { wins = wins }, tutorial = { wins = lessons } }
				profileRemotes.Snapshot.OnClientEvent:__fire({ profile = fakeProfile, status = status or "ok" })
			end
			localPlayer:SetAttribute("TutorialDone", true)
			profile(0, 1)
			chosen("easy", "урок пропущен или пройден, побед нет, а бот не лёгкий")
			local enough = require("Config").Bot.easyUntilWins
			profile(enough - 1, 1)
			chosen("easy", "побед ещё мало, а бот уже не лёгкий")
			profile(enough, 0)
			chosen(normal, "побед хватает, а бот всё ещё лёгкий")
			stats.normalLosses = 2
			profile(enough, 0)
			chosen("easy", "два поражения подряд от Среднего, а предложен не лёгкий бот")
			local why = find("BattleUI", "Status")
			do -- «Поиск остановлен» с прошлого размера экрана ещё висит: четыре секунды прошли
				local real = os
				os = setmetatable({ clock = function()
					return real.clock() + 10
				end }, { __index = real })
				profile(enough, 0)
				stats.normalLosses = nil
				profile(enough, 0)
				stats.normalLosses = 2
				profile(enough, 0)
				os = real
			end
			if not shown(why) or not why.Text:find("потренируйтесь", 1, true) then
				bad("Лёгкий вернулся, а почему, не сказано: " .. "«" .. why.Text .. "»")
			end
			inside(why, "почему Лёгкий")
			apart({ { why, "почему Лёгкий" }, { diff, "сложность" }, { find("BattleUI", "SearchButton"), "«В бой»" } })
			stats.normalLosses = nil
			profile(enough, 0)
			if why.Text:find("потренируйтесь", 1, true) then
				bad("Средний вернулся, а строка про Лёгкого осталась")
			end
			localPlayer:SetAttribute("TutorialDone", false)
			chosen(normal, "побед хватает, урок обойдён, а бот всё ещё лёгкий")
			profile(0, 0, "readonly") -- настоящий профиль не загрузился: судим по уроку
			chosen("easy", "без профиля новичку мимо урока предложен не лёгкий бот")
			localPlayer:SetAttribute("TutorialDone", true)
			chosen(normal, "без профиля прошедшему урок предложен не обычный бот")
			localPlayer:SetAttribute("TutorialDone", was)
			fakeProfile.stats = stats
			profileRemotes.Snapshot.OnClientEvent:__fire({ profile = fakeProfile, status = "ok" })
		end
		local botParts = { { diff, "сложность" }, { find("BattleUI", "SearchButton"), "«В бой»" }, modeParts[1], modeParts[4], modeParts[5], modeParts[6] }
		apart(botParts)
		-- вышел из круга во время поиска: «остановлен» только после ответа сервера, а если бой уже найден — так и пишем
		do
			local line = find("BattleUI", "Status")
			local function leaveWhileSearching(answer, want, text)
				standIn("duel")
				battle.Lobby.OnClientEvent:__fire({ status = "queued", mode = "duel", waiting = { duel = 1 }, online = 2 })
				standIn(nil)
				if string.find(line.Text, "остановлен", 1, true) then
					bad("поиск назван остановленным до ответа сервера")
				end
				battle.Lobby.OnClientEvent:__fire({ status = answer, mode = "duel", waiting = {}, online = 2 })
				if not string.find(line.Text, want, 1, true) then
					bad(text .. ": «" .. line.Text .. "»")
				end
			end
			leaveWhileSearching("moving", "Бой найден", "бой нашёлся раньше отмены, а строка другая")
			leaveWhileSearching("idle", "Поиск остановлен", "после отмены нет «Поиск остановлен»")
		end
		-- комната после боя с ботом: «В лобби» и «Ещё раз» рядом; нажал — обе пропали; в дуэли только «В лобби»
		do
			local toLobby, again = find("BattleUI", "ToLobby"), find("BattleUI", "Again")
			local function afterMatch(room)
				room.mode, room.need, room.here, room.started = "bot", 1, 1, true
				battle.Lobby.OnClientEvent:__fire({ status = "idle", online = 1, waiting = {}, room = room })
			end
			afterMatch({ backIn = 17, canAgain = true, againBot = "normal" })
			if not string.find(again.Text, "Средний", 1, true) then
				bad("на «Ещё раз» в комнате нет сложности")
			end
			if not shown(toLobby) or not shown(again) then
				bad("после боя с ботом нет «В лобби» или «Ещё раз»")
			end
			for _, b in ipairs({ { toLobby, "«В лобби»" }, { again, "«Ещё раз»" } }) do
				inside(b[1], b[2])
				finger(b[1], b[2], 44)
			end
			apart({ { toLobby, "«В лобби»" }, { again, "«Ещё раз»" }, { find("BattleUI", "Status"), "строка комнаты" } })
			afterMatch({ again = true })
			if shown(toLobby) or shown(again) or not string.find(find("BattleUI", "Status").Text, "новый бой", 1, true) then
				bad("после «Ещё раз» кнопки остались или нет строки «Начинаем новый бой»")
			end
			afterMatch({ backIn = 17 })
			if not shown(toLobby) or shown(again) then
				bad("без предложения видна «Ещё раз» или нет «В лобби»")
			end
			lobbyState()
		end
		-- поиск: панель закрыта, сверху строка поиска и «Отмена»
		standIn("duel")
		battle.Lobby.OnClientEvent:__fire({ status = "queued", mode = "duel", waiting = { duel = 1 }, online = 2 })
		local cancel, status = find("BattleUI", "Cancel"), find("BattleUI", "Status")
		if not shown(cancel) or not shown(status) or shown(find("BattleUI", "RacePanel")) then
			bad("в поиске нет «Отмены» или строки поиска, или выбор замка не спрятан")
		end
		inside(cancel, "«Отменить поиск»")
		inside(status, "строка поиска")
		apart({ { cancel, "«Отменить поиск»" }, { status, "строка поиска" }, bottom[1], bottom[2], bottom[3], bottom[4] })
		lobbyCard("поиск боя", { { cancel, "«Отменить поиск»" }, { status, "строка поиска" }, bottom[1], bottom[2], bottom[3], bottom[4] })
		lobbyState()

		-- никто не нашёлся за 30 с: бой с ботом прямо отсюда (отчёт dot 279)
		do
			local realOs, ahead = os, 0
			os = setmetatable({ clock = function() return realOs.clock() + ahead end }, { __index = realOs })
			local sent = {}
			local oldFire = rawget(battle.Lobby, "FireServer")
			rawset(battle.Lobby, "FireServer", function(_, ...)
				table.insert(sent, table.concat({ ... }, " "))
			end)
			local bots, line = find("BattleUI", "PlayBots"), find("BattleUI", "Status")
			local function says(want, what)
				if not string.find(line.Text, want, 1, true) then
					bad(what .. ": «" .. line.Text .. "»")
				end
			end
			local function party(n, mode, lead)
				local members = {}
				for i = 1, n do
					members[i] = { name = "Игрок" .. i, leader = i == 1, ready = true, me = i == (lead and 1 or 2) }
				end
				return { isLeader = lead, mode = mode, allReady = true, members = members }
			end
			local function search(mode, group, waiting)
				battle.Lobby.OnClientEvent:__fire({ status = "queued", mode = mode, waiting = waiting, online = 3, party = group })
			end
			local function longWait(mode, group, waiting)
				battle.Lobby.OnClientEvent:__fire({ status = "idle", waiting = {}, online = 3, party = group })
				standIn(nil)
				standIn(mode)
				search(mode, group, waiting)
				if shown(bots) then
					bad("бой с ботом предложен сразу, без ожидания")
				end
				ahead += 31
				heartbeat:__fire(0.01)
				search(mode, group, waiting)
				sent = {}
			end
			local function button(name)
				if not shown(bots) or bots.Text ~= name then
					bad("нет кнопки «" .. name .. "»")
				end
				inside(bots, "«" .. name .. "»")
				finger(bots, "«" .. name .. "»", 44)
				inside(line, "строка поиска")
				if compact then -- герой стоит посередине экрана: полоса поиска остаётся в верхней части
					local _, by, _, bh = rect(bots)
					if by + bh > 125 then
						bad(string.format("поиск закрывает героя: низ кнопки на %d", by + bh))
					end
				end
				apart({ { bots, "«" .. name .. "»" }, { cancel, "«Отменить поиск»" }, { line, "строка поиска" }, bottom[1], bottom[2], bottom[3], bottom[4] })
			end
			longWait("duel", nil, { duel = 1, team = 1 })
			button("Играть с ботом")
			says("Соперник пока", "один в «1 на 1»")
			says("Не выходите из круга", "нет предупреждения про круг")
			says("В круге «2 на 2» ждёт 1 игрок", "не видно, кто ждёт в другом круге")
			bots.Activated:__fire()
			if #sent ~= 1 or not string.find(sent[1], "mode bot", 1, true) then
				bad("«Играть с ботом» не начала бой: " .. table.concat(sent, "; "))
			end
			-- круг теперь считается кругом боя с ботом: стоим — поиск не снят, вышли — снят
			search("bot", nil, { bot = 1 })
			heartbeat:__fire(1)
			if #sent ~= 1 then
				bad("игрок стоит на месте, а поиск снят: " .. table.concat(sent, "; "))
			end
			standIn(nil)
			if sent[2] ~= "cancel" then
				bad("вышел из круга, а бой с ботом не отменён")
			end
			-- нажал и вышел раньше, чем ответил сервер: отмена всё равно уходит
			longWait("duel", nil, { duel = 1 })
			bots.Activated:__fire()
			standIn(nil)
			if sent[#sent] ~= "cancel" then
				bad("«Играть с ботом» и сразу из круга: поиск не отменён")
			end
			battle.Lobby.OnClientEvent:__fire({ status = "idle", waiting = {}, online = 1 })
			standIn("duel")
			sent = {}
			find("BattleUI", "SearchButton").Activated:__fire()
			standIn(nil)
			if sent[#sent] ~= "cancel" then
				bad("«Найти бой» и сразу из круга: поиск не отменён")
			end
			longWait("teambot", nil, { teambot = 1 })
			button("Играть с ботом")
			says("Напарник пока", "в бою с ботами ждут напарника")
			longWait("team", party(2, "team", true), { team = 2 })
			button("Вдвоём против ботов")
			bots.Activated:__fire()
			if #sent ~= 1 or not string.find(sent[1], "partyMode teambot", 1, true) then
				bad("«Вдвоём против ботов» не сменила режим группы: " .. table.concat(sent, "; "))
			end
			local agreed = party(2, "teambot", true)
			agreed.difficulty = string.match(sent[1] or "", "teambot (%a+)") -- сервер возвращает сложность, которую получил
			battle.Lobby.OnClientEvent:__fire({ status = "idle", waiting = {}, online = 3, party = agreed })
			ahead += 2
			heartbeat:__fire(1)
			if #sent ~= 1 or not shown(find("BattleUI", "PartyStart")) then
				bad("режим группы вернулся к кругу, или нет «Начать»: " .. table.concat(sent, "; "))
			end
			longWait("team", party(3, "team", true), { team = 3 })
			says("нужен четвёртый", "группе из трёх")
			if shown(bots) then
				bad("группе из трёх предложен бой с ботами")
			end
			longWait("team", party(2, "team", false), { team = 2 })
			says("Лидер может", "напарнику лидера")
			if shown(bots) then
				bad("кнопка боя с ботами видна не лидеру")
			end
			-- трое в круге боя с ботами: сразу видно, что не поместятся
			battle.Lobby.OnClientEvent:__fire({ status = "idle", waiting = {}, online = 3, party = party(3, "bot", true) })
			standIn("bot")
			says("Вас 3", "трое в круге на двоих")
			standIn(nil)
			rawset(battle.Lobby, "FireServer", oldFire)
			os = realOs
			lobbyState()
		end

		-- друзья: «Друзья» в лобби открывает окно; лидер группы из четырёх в круге «2 на 2» — «Начать» и «Стороны»
		do
			local other = Instance.new("Player")
			other.Name, other.DisplayName = "Боря", "Боря"
			standIn("team")
			battle.Lobby.OnClientEvent:__fire({ status = "idle", online = 4, waiting = {},
				party = { isLeader = true, mode = "team", allReady = false, max = 4,
					sides = { { "Аня", "Боря" }, { "Вика", "Гоша" } }, members = {
					{ name = "Аня", leader = true, ready = true, me = true }, { name = "Боря", ready = false },
					{ name = "Вика", ready = true }, { name = "Гоша", ready = false } } },
				people = { { player = other, name = "Боря", userId = 2, together = true }, { player = other, name = "Вика", userId = 3 } },
				invites = { { player = other, name = "Вика", userId = 3 } } })
			local startBtn, sidesBtn = find("BattleUI", "PartyStart"), find("BattleUI", "SidesButton")
			if not shown(startBtn) or not shown(sidesBtn) then
				bad("у лидера группы в круге нет «Начать» или «Стороны»")
			end
			local row = { { find("BattleUI", "FriendsButton"), "«Друзья»" }, { startBtn, "«Начать»" }, { sidesBtn, "«Стороны»" },
				{ find("BattleUI", "Status"), "строка группы" }, modeParts[1], modeParts[4], modeParts[5], modeParts[6] }
			for k, p in ipairs(row) do
				inside(p[1], p[2])
				if compact and k <= 2 then
					finger(p[1], p[2], 44)
				end
			end
			apart(row)
			local popup = find("FriendsUI", "InvitePopup")
			if not shown(popup) then
				bad("приглашение в группу не всплыло")
			end
			inside(popup, "приглашение в группу")
			finger(find("FriendsUI", "Accept"), "«Принять»", 44)
			standIn(nil)
			find("BattleUI", "LobbyFriendsButton").MouseButton1Click:__fire()
			local panel = find("FriendsUI", "FriendsPanel")
			if not shown(panel) then
				bad("окно «Друзья и группа» не открылось")
			end
			inside(panel, "окно «Друзья и группа»")
			for _, n in ipairs({ "Close", "LeaveParty", "InviteGame", "Invite", "Friend" }) do
				inside(find("FriendsUI", n), n)
				finger(find("FriendsUI", n), n, 40)
			end
			-- Roblox не дал позвать в игру: кнопка говорит об этом, а не молчит
			do
				local social, invite = game:GetService("SocialService"), find("FriendsUI", "InviteGame")
				local was = invite.Text
				local keep = rawget(social, "CanSendGameInviteAsync")
				for _, answer in ipairs({ function() return false end, function() error("нет связи") end }) do
					invite.Text = was
					rawset(social, "CanSendGameInviteAsync", answer)
					invite.Activated:__fire()
					if invite.Text ~= "Сейчас позвать нельзя" then
						bad("приглашение в игру не удалось, а кнопка молчит")
					end
				end
				rawset(social, "CanSendGameInviteAsync", keep)
				invite.Text = was
			end
			-- «Мой замок» закрывает «Друзей», а начало матча — и окно, и приглашение (отчёт dot 304)
			do
				RS.HomeBaseRemotes.Request.OnClientEvent:__fire({ popup = { kind = "picker" } })
				if shown(panel) then
					bad("«Друзья» остались поверх «Моего замка»")
				end
				find("BattleUI", "LobbyFriendsButton").MouseButton1Click:__fire()
				if not shown(panel) then
					bad("«Друзья» не открылись поверх «Моего замка»")
				end
				battle.Lobby.OnClientEvent:__fire({ status = "idle", online = 2, waiting = {}, invites = { { player = other, name = "Вика", userId = 3 } } })
				local side = localPlayer:GetAttribute("MatchSide")
				localPlayer:SetAttribute("MatchSide", 1)
				if shown(panel) or shown(popup) then
					bad("«Друзья» или приглашение в группу остались в матче")
				end
				localPlayer:SetAttribute("MatchSide", side)
				if not shown(popup) then
					bad("приглашение в группу не вернулось")
				end
			end
			find("FriendsUI", "Close").Activated:__fire()
			-- не лидер: лидер выбрал режим — панель «Готов» открывается сама
			battle.Lobby.OnClientEvent:__fire({ status = "idle", online = 2, waiting = {},
				party = { isLeader = false, mode = "duel", allReady = false, members = {
					{ name = "Боря", leader = true, ready = true }, { name = "Аня", ready = false, me = true } } } })
			local ready = find("BattleUI", "PartyReady")
			if not shown(ready) or not shown(find("BattleUI", "RacePanel")) then
				bad("напарнику не открылась панель «Готов» с выбором замка")
			end
			inside(ready, "«Готов»")
			finger(ready, "«Готов»", 44)
			find("BattleUI", "ClosePanel").MouseButton1Click:__fire()
			if shown(find("BattleUI", "RacePanel")) then
				bad("крестик не закрыл панель")
			end
			-- опытный лидер и новичок: пока лидер не выбрал сам, предлагаем Лёгкого и сообщаем серверу
			do
				local normal, stats = require("Config").Bot.default, fakeProfile.stats
				fakeProfile.stats = table.clone(stats)
				fakeProfile.stats.byMode = { bot = { wins = 50 } }
				profileRemotes.Snapshot.OnClientEvent:__fire({ profile = fakeProfile, status = "ok" })
				local sent, oldFire = {}, rawget(battle.Lobby, "FireServer")
				rawset(battle.Lobby, "FireServer", function(_, ...)
					table.insert(sent, table.concat({ ... }, " "))
				end)
				local function group(green, difficulty)
					battle.Lobby.OnClientEvent:__fire({ status = "idle", online = 2, waiting = {},
						party = { isLeader = true, mode = "teambot", difficulty = difficulty, green = green, allReady = false, members = {
							{ name = "Аня", leader = true, ready = true, me = true }, { name = "Боря", ready = false } } } })
				end
				local function picked(id, what)
					if find("BattleUI", "Difficulty_" .. id).BackgroundColor3 ~= find("BattleUI", "PartyReady").BackgroundColor3 then
						bad(what)
					end
				end
				standIn("teambot")
				group(false, normal)
				picked(normal, "опытной группе предложен не обычный бот")
				heartbeat:__fire(2)
				if #sent > 0 then
					bad("сложность группы та же, а клиент её шлёт: " .. table.concat(sent, "; "))
				end
				group(true, normal)
				picked("easy", "группе с новичком предложен не Лёгкий бот")
				heartbeat:__fire(2)
				if sent[1] ~= "partyMode teambot easy" then
					bad("сервер не узнал про Лёгкого для группы: " .. table.concat(sent, "; "))
				end
				group(true, "easy")
				sent = {}
				heartbeat:__fire(2)
				if #sent > 0 then
					bad("сложность уже принята, а клиент её шлёт снова")
				end
				rawset(battle.Lobby, "FireServer", oldFire)
				fakeProfile.stats = stats
				profileRemotes.Snapshot.OnClientEvent:__fire({ profile = fakeProfile, status = "ok" })
				standIn(nil)
			end
			-- участник группы видит сложность лидера, а не свою, и нажатием её не меняет
			do
				local function picked(id)
					return find("BattleUI", "Difficulty_" .. id).BackgroundColor3 == find("BattleUI", "SearchButton").BackgroundColor3
				end
				for _, id in ipairs({ "hard", "normal" }) do
					battle.Lobby.OnClientEvent:__fire({ status = "idle", online = 2, waiting = {},
						party = { isLeader = false, mode = "teambot", difficulty = id, allReady = false, members = {
							{ name = "Боря", leader = true, ready = true }, { name = "Аня", ready = false, me = true } } } })
					if not shown(find("BattleUI", "Difficulty")) or not picked(id) then
						bad("участник группы не видит сложность лидера: " .. id)
					end
				end
				find("BattleUI", "Difficulty_easy").Activated:__fire()
				if picked("easy") or not picked("normal") then
					bad("участник группы сменил сложность лидера у себя на экране")
				end
				if not string.find(find("BattleUI", "Status").Text, "выбирает лидер", 1, true) then
					bad("участнику группы не сказали, кто выбирает сложность")
				end
				-- лидер вышел, лидер теперь я: сложность группы остаётся; группы больше нет — своя, и строка про лидера гаснет
				standIn("teambot")
				battle.Lobby.OnClientEvent:__fire({ status = "idle", online = 2, waiting = {},
					party = { isLeader = true, mode = "teambot", difficulty = "hard", allReady = false, members = {
						{ name = "Аня", leader = true, ready = true, me = true }, { name = "Вика", ready = false } } } })
				if find("BattleUI", "Difficulty_hard").BackgroundColor3 ~= find("BattleUI", "SearchButton").BackgroundColor3 then
					bad("новый лидер видит не сложность группы")
				end
				if string.find(find("BattleUI", "Status").Text, "выбирает лидер", 1, true) then
					bad("строка «Сложность выбирает лидер» осталась у нового лидера")
				end
				battle.Lobby.OnClientEvent:__fire({ status = "idle", online = 2, waiting = {} })
				if picked("hard") then
					bad("группы нет, а сложность всё ещё её")
				end
				standIn(nil)
			end
			lobbyState()
		end

		-- «Мой замок»: открывает окно выбора замка (HomeBaseUI, CastlePicker), а не панель зоны
		do
			local home = find("HomeBaseUI", "HomeButton")
			home.MouseButton1Click:__fire()
			local picker = find("HomeBaseUI", "CastlePicker")
			if not shown(picker) or shown(find("BattleUI", "SearchButton")) then
				bad("«Мой замок» не открыл выбор замка")
			end
			inside(picker, "выбор замка")
			finger(picker.Close, "закрытие «Моего замка»", compact and 44 or 28)
			finger(picker.EnterOwn, "«Войти в свой замок»", 40)
			for _, d in ipairs(touchScreen and pg.HomeBaseUI:GetDescendants() or {}) do
				if d.ClassName == "TextButton" and shown(d) then
					finger(d, "окна замка, «" .. d.Text .. "»", 44)
				end
			end
			for _, d in ipairs(picker:GetDescendants()) do
				if compact and (d.ClassName == "TextButton" or d.ClassName == "TextLabel") and d.Text ~= "" and shown(d) then
					local _, _, _, _, k = rect(d)
					if d.TextSize * k < 11 then
						bad(string.format("«Мой замок»: мелкий текст %.1f «%s»", d.TextSize * k, d.Text))
					end
					-- в Studio терялся конец подсказки «…через окно «Друзья»»
					if d.ClassName == "TextLabel" and d.TextWrapped then
						textFits(d, "«Мой замок»")
					end
				end
			end
			if (pg.HomeBaseUI.DisplayOrder or 0) <= (pg.BattleUI.DisplayOrder or 0) then
				bad("кнопки лобби лежат поверх «Моего замка»")
			end
			picker.Visible = false
		end
		standIn("duel") -- дальше проверки окон поверх открытой панели

		-- «Инвентарь» в лобби видна всегда (отчёт dot 60): на телефоне в нижнем ряду, под палец, ни на что не налезает
		local lobbyCollection = find("HomeBaseUI", "LobbyCollectionButton")
		if not shown(lobbyCollection) then
			bad("нет кнопки «Инвентарь» в лобби")
		end
		inside(lobbyCollection, "«Инвентарь» в лобби")
		finger(lobbyCollection, "«Инвентарь» в лобби", 44)
		-- метка «!»: только когда печатей хватает на следующую награду
		do
			local mark = lobbyCollection:FindFirstChild("ClaimMark")
			local seals = fakeProfile.currencies.seals
			for _, c in ipairs({ { 0, false }, { 100000, true } }) do
				fakeProfile.currencies.seals = c[1]
				RS.ProfileRemotes.Snapshot.OnClientEvent:__fire({ profile = fakeProfile, status = "ok" })
				if not mark or (mark.Visible == true) ~= c[2] then
					bad("метка «!» на «Инвентаря» при печатях " .. c[1])
				end
			end
			inside(mark, "метка «!» на «Инвентаря»")
			fakeProfile.currencies.seals = seals
			RS.ProfileRemotes.Snapshot.OnClientEvent:__fire({ profile = fakeProfile, status = "ok" })
		end
		local withCollection = table.clone(modeParts)
		withCollection[5] = { lobbyCollection, "«Инвентарь» в лобби" }
		apart(withCollection)
		-- «Статистика» в лобби: в углу выбора расы, на экране, не налезает на режимы, открывает окно
		local statsButton = find("BattleUI", "StatsButton")
		if not shown(statsButton) then
			bad("«Статистика» не видна в лобби")
		end
		inside(statsButton, "«Статистика» в лобби")
		finger(statsButton, "«Статистика» в лобби", compact and 26 or 30)
		apart({ { statsButton, "«Статистика» в лобби" }, modeParts[2], modeParts[3], modeParts[4], modeParts[5], modeParts[6] })
		statsButton.Activated:__fire()
		if not pg.Stats.Enabled then
			bad("«Статистика» в лобби не открыла окно")
		end
		inside(find("Stats", "Window"), "окно статистики")
		inside(find("Stats", "Close"), "закрытие статистики")
		finger(find("Stats", "Close"), "закрытие статистики", compact and 26 or 30)
		inside(find("Stats", "Graphics"), "«Графика» в статистике")
		finger(find("Stats", "Graphics"), "«Графика» в статистике", compact and 40 or 30)
		apart({ { find("Stats", "Graphics"), "«Графика» в статистике" }, { find("Stats", "Close"), "закрытие статистики" },
			{ find("Stats", "Total"), "строка «всего»" } })
		do -- выбор графики: из профиля, потом сам игрок, и старый снимок профиля его не отменяет
			local Lite, b = require("LiteMode"), find("Stats", "Graphics")
			local function snapshot(value)
				fakeProfile.settings.graphics = value
				profileRemotes.Snapshot.OnClientEvent:__fire({ profile = fakeProfile, status = "ok" })
			end
			if not graphicsPicked then
				graphicsPicked = true
				snapshot("full")
				assert(Lite.choice() == "full" and not Lite.isOn(), "ui: выбор графики из профиля не применился")
				b.Activated:__fire()
				assert(fakeProfile.settings.graphics == "auto", "ui: первое нажатие «Графики» не ушло в профиль сразу")
				b.Activated:__fire()
				assert(Lite.choice() == "light" and Lite.isOn() and string.find(b.Text, "лёгкая"), "ui: кнопка «Графика» не листает выбор")
				snapshot("full")
				assert(Lite.choice() == "light", "ui: старый профиль отменил выбор игрока")
				b.Activated:__fire()
				b.Activated:__fire()
				assert(Lite.choice() == "auto", "ui: «Графика» не вернулась на «Авто»")
			end
		end
		do
			local _, _, sw, sh, ss = rect(find("Stats", "Window"))
			print(string.format("-- %d×%d: окно статистики %d×%d (масштаб %.2f)", sz[1], sz[2], sw, sh, ss))
		end
		if pg.Stats.DisplayOrder <= pg.MatchReward.DisplayOrder or pg.Stats.DisplayOrder <= pg.BattleUI.DisplayOrder then
			bad("окно статистики лежит под карточкой итога или под лобби")
		end
		find("Stats", "Close").Activated:__fire()
		-- карточка наград после матча и окно коллекции: целиком на экране, кнопки под палец
		profileRemotes.MatchReward.OnClientEvent:__fire({ result = "draw", drawText = "Ничья: оба замка пали", seals = 330,
			match = { result = "draw", gold = 12400, camps = 14, towers = 4, armyLevel = 12, seconds = 3725, records = { gold = true } },
			lines = { { text = "За ничью", amount = 90 }, { text = "Учебный матч", amount = 120 },
				{ text = "Первый матч дня", amount = 30 }, { text = "3-й матч недели", amount = 120 } },
			unlocked = { "Нашивка новичка", "Жест «Приветствие»" },
			summary = { balance = 250, matches = 3, owned = 2, total = 12, next = { id = "banner_1", name = "Знамя своей расы", price = 140 } } })
		local card = find("MatchReward", "Card")
		inside(card, "карточка наград матча")
		for _, d in ipairs(card:GetDescendants()) do
			if d:IsA("TextLabel") and string.find(d.Text, "Ничья:", 1, true) then
				textFits(d, "заголовок карточки при ничьей")
			end
		end
		for _, name in ipairs({ "Взять", "Инвентарь", "Дальше", "Статистика" }) do
			inside(find("MatchReward", name), "кнопка карточки " .. name)
			finger(find("MatchReward", name), "кнопка карточки " .. name, 44)
		end
		apart({ { find("MatchReward", "Взять"), "«Взять»" }, { find("MatchReward", "Инвентарь"), "«Инвентарь»" }, { find("MatchReward", "Дальше"), "«Дальше»" } })
		-- «Статистика» с карточки: окно поверх, карточка остаётся под ним
		find("MatchReward", "Статистика").Activated:__fire()
		if not pg.Stats.Enabled or not pg.MatchReward.Enabled then
			bad("«Статистика» на карточке не открыла окно поверх карточки")
		end
		find("Stats", "Close").Activated:__fire()
		-- карточка прошлого матча, пришедшая после начала нового, не открывается; своя — открывается
		find("MatchReward", "Дальше").Activated:__fire()
		localPlayer:SetAttribute("MatchId", 2)
		local function lateCard(id)
			profileRemotes.MatchReward.OnClientEvent:__fire({ result = "win", seals = 100, lines = {}, unlocked = {}, matchId = id,
				summary = { balance = 250, matches = 3, owned = 2, total = 12, next = { id = "banner_1", name = "Знамя своей расы", price = 140 } } })
			return pg.MatchReward.Enabled
		end
		if lateCard(1) then
			bad("карточка прошлого матча открылась поверх нового")
		end
		if not lateCard(2) then
			bad("карточка своего матча не открылась")
		end
		localPlayer:SetAttribute("MatchId", nil)
		-- после боя с ботом на месте «Инвентаря» — «Ещё раз» с отсчётом; без предложения всё как было
		localPlayer:SetAttribute("RematchBot", "normal")
		localPlayer:SetAttribute("Rematch", workspace:GetServerTimeNow() + 15)
		do
			local again = find("MatchReward", "Ещё раз")
			if not again or not again.Visible or find("MatchReward", "Инвентарь").Visible then
				bad("«Ещё раз» не встало на место «Инвентаря»")
			else
				if not string.find(again.Text, "Средний", 1, true) or not string.find(again.Text, "15", 1, true) then
					bad("на «Ещё раз» карточки нет сложности или отсчёта: " .. again.Text)
				end
				inside(again, "кнопка карточки «Ещё раз»")
				finger(again, "кнопка карточки «Ещё раз»", 44)
				apart({ { find("MatchReward", "Взять"), "«Взять»" }, { again, "«Ещё раз»" }, { find("MatchReward", "Дальше"), "«Дальше»" } })
			end
		end
		localPlayer:SetAttribute("RematchBot", nil)
		localPlayer:SetAttribute("Rematch", nil)
		if find("MatchReward", "Ещё раз").Visible or not find("MatchReward", "Инвентарь").Visible then
			bad("предложение кончилось, а «Ещё раз» осталось")
		end
		find("MatchReward", "Инвентарь").Activated:__fire()
		if pg.MatchReward.Enabled or not pg.Collection.Enabled then
			bad("«Инвентарь» на карточке не открыла окно инвентаря")
		end
		inside(find("Collection", "Window"), "окно инвентаря")
		do
			local _, _, cw, ch, cs = rect(find("Collection", "Window"))
			local _, _, kw, kh, ks = rect(card)
			print(string.format("-- %d×%d: карточка наград %d×%d (масштаб %.2f), коллекция %d×%d (масштаб %.2f)", sz[1], sz[2], kw, kh, ks, cw, ch, cs))
		end
		inside(find("Collection", "Close"), "закрытие инвентаря")
		finger(find("Collection", "Close"), "закрытие инвентаря", 44)
		-- следующая награда берётся со своей карточки: окно открылось на её разделе, запрос уходит серверу один раз
		do
			local card = find("Collection", "Tile_banner_Kingdom")
			if not shown(card) or not card.NextTag.Visible or not find("Collection", "Tab_banners").ClaimMark.Visible then
				bad("следующая награда не помечена на своей карточке")
			end
			if card.PriceBox.PriceText.Text ~= "Взять 140" then
				bad("на карточке следующей награды: " .. card.PriceBox.PriceText.Text)
			end
			local claim, asked, number = profileRemotes.ClaimReward, {}, nil
			rawset(claim, "FireServer", function(_, id, request)
				number = request
				table.insert(asked, id)
			end)
			find("Collection", "Tile_banner_Temple").Activated:__fire()
			if #asked ~= 0 or not string.find(find("Collection", "Foot").Text, "по порядку", 1, true) then
				bad("награда не по очереди: нет подсказки")
			end
			textFits(find("Collection", "Foot"), "подсказка о порядке наград")
			card.Activated:__fire()
			card.Activated:__fire()
			if #asked ~= 1 or asked[1] ~= "banner_1" then
				bad("«Взять» на карточке: запросов " .. #asked)
			end
			rawset(claim, "FireServer", nil)
			profileRemotes.MatchReward.OnClientEvent:__fire({ claim = true, ok = false, text = "Не хватает печатей.", item = "banner_1", request = number })
		end
		for _, id in ipairs({ "badges", "swords", "army", "emotes", "boosts", "banners" }) do
			local tab = find("Collection", "Tab_" .. id)
			tab.Activated:__fire()
			inside(tab, "раздел инвентаря " .. id)
			finger(tab, "раздел инвентаря " .. id, 36)
			local seen = 0
			for _, d in ipairs(find("Collection", "Window"):GetChildren()) do
				if string.sub(d.Name, 1, 5) == "Tile_" and d.Visible then
					seen += 1
					inside(d, "карточка " .. d.Name)
					finger(d, "карточка " .. d.Name, 44)
					textFits(d.ItemName, "инвентарь, " .. d.Name)
					if d.ItemNote.Visible then
						textFits(d.ItemNote, "инвентарь, " .. d.Name)
					end
					if not d:FindFirstChild("Stage") then
						bad("карточка " .. d.Name .. " без предмета")
					end
				end
			end
			if seen == 0 then
				bad("в разделе инвентаря " .. id .. " пусто")
			end
			textFits(find("Collection", "Foot"), "нижняя строка инвентаря, " .. id)
		end
		-- модели доехали: на каждой карточке встаёт объёмный предмет (жест показывает копия персонажа), иконка уходит
		if not RS:FindFirstChild("CollectionModels") then
			local before = localPlayer.Character
			local body = Instance.new("Model")
			for _, name in ipairs({ "HumanoidRootPart", "UpperTorso", "LowerTorso", "RightUpperArm", "RightHand", "Head" }) do
				local p = Instance.new("Part")
				p.Name, p.CFrame, p.Parent = name, CFrame.new(3, 5, 7), body
			end
			localPlayer.Character = body
			local store = Instance.new("Folder")
			store.Name = "CollectionModels"
			local names = { "Reward_Badge", "Reward_FrameGuard", "Reward_FrameVeteran", "Reward_FrameConqueror", "Reward_Stone", "Reward_Elixir", "Reward_Power", "Sword_matte", "Sword_engraved", "Parade" }
			for _, race in ipairs(require("Races").Order) do
				table.insert(names, "Reward_Banner_" .. race)
			end
			for _, name in ipairs(names) do
				local model = Instance.new("Model")
				model.Name = name
				local root = Instance.new("Part")
				root.Name, root.Size, root.CFrame, root.Parent = "Root", Vector3.new(2, 5, 2), CFrame.new(), model
				model.PrimaryPart = root
				model:SetAttribute("Kind", "Kingdom_Spear")
				model:SetAttribute("Pieces", 1)
				model.Parent = store
			end
			store.Parent = RS
			for _, id in ipairs({ "badges", "swords", "army", "emotes", "boosts", "banners" }) do
				find("Collection", "Tab_" .. id).Activated:__fire()
				game:GetService("RunService").RenderStepped:__fire(1 / 30)
				for _, d in ipairs(find("Collection", "Window"):GetChildren()) do
					if string.sub(d.Name, 1, 5) == "Tile_" then
						local stage = d:FindFirstChild("Stage")
						if d.Visible and (not stage or stage:FindFirstChild("StageIcon").Visible) then
							bad("предмет не встал на карточку " .. d.Name)
						elseif not d.Visible and stage then
							bad("предмет спрятанного раздела остался " .. d.Name)
						end
					end
				end
			end
			localPlayer.Character = before
		end
		-- лавка гоблина в лобби: все разделы помещаются, кнопки под палец, тексты влезают в строку
		find("Collection", "Close").Activated:__fire()
		game:GetService("ProximityPromptService").PromptTriggered:__fire({ Name = "MerchantShop" }, localPlayer)
		if not pg.LobbyShop.Enabled then
			bad("кнопка у прилавка не открыла лавку")
		end
		-- Арена: лавка огра закрывается на платформе, в бою и при выходе; зов в замок виден над лавкой и ждёт конца боя
		do
			RS.HomeBaseRemotes.Request.OnClientEvent:__fire({ popup = { kind = "invite", from = 7, name = "Вика" } })
			local ask = find("HomeAsk", "Ask")
			if not shown(ask) or pg.HomeAsk.DisplayOrder <= pg.LobbyShop.DisplayOrder then
				bad("приглашение в замок скрыто под лавкой")
			end
			inside(ask, "приглашение в замок")
			for _, busy in ipairs({ "pad", "run" }) do
				localPlayer:SetAttribute("TrialBusy", busy)
				if pg.LobbyShop.Enabled then
					bad("лавка огра осталась открытой: " .. busy)
				end
				if pg.HomeAsk.Enabled ~= (busy == "pad") then
					bad("приглашение в замок на Арене: " .. busy)
				end
				localPlayer:SetAttribute("TrialBusy", nil)
				game:GetService("ProximityPromptService").PromptTriggered:__fire({ Name = "MerchantShop" }, localPlayer)
			end
			ask.Visible = false
		end
		inside(find("LobbyShop", "Window"), "окно лавки гоблина")
		inside(find("LobbyShop", "Close"), "закрытие лавки гоблина")
		finger(find("LobbyShop", "Close"), "закрытие лавки гоблина", 44)
		for _, s in ipairs(require("Economy").Sections) do
			local tab = find("LobbyShop", "Tab_" .. s.id)
			tab.Activated:__fire()
			inside(tab, "раздел «" .. s.name .. "»")
			finger(tab, "раздел «" .. s.name .. "»", 36)
			local rows = 0
			for _, row in ipairs(find("LobbyShop", "List"):GetChildren()) do
				if string.sub(row.Name, 1, 5) == "Item_" and row.Visible then
					rows += 1
					finger(row.Buy, "купить " .. row.Name, 36)
					textFits(row.ItemName, "лавка, " .. row.Name)
					textFits(row.ItemNote, "лавка, " .. row.Name)
				end
			end
			if rows == 0 then
				bad("в разделе «" .. s.name .. "» пусто")
			end
		end
		do -- наборы: состав подписан, цена видна, купить можно пальцем
			local tab = find("LobbyShop", "Tab_sets")
			tab.Activated:__fire()
			inside(tab, "раздел «Наборы»")
			local rows, asked = 0, nil
			rawset(game:GetService("MarketplaceService"), "PromptProductPurchase", function(_, _, id)
				asked = id
			end)
			for _, row in ipairs(find("LobbyShop", "List"):GetChildren()) do
				if (string.sub(row.Name, 1, 4) == "Set_" or string.sub(row.Name, 1, 5) == "Pack_") and row.Visible then
					rows += 1
					asked = nil
					finger(row.Robux, "купить " .. row.Name, 36)
					row.Robux.Activated:__fire()
					if not asked and row.Robux.Text ~= "Недоступно" then
						bad("набор не покупается: " .. row.Name)
					end
					for _, part in ipairs(row:GetChildren()) do
						if part.ClassName == "TextLabel" then
							textFits(part, "лавка, " .. row.Name)
						end
					end
				end
			end
			-- живые обложки: на обычной и лёгкой графике идут без ошибок, у каждого слоя есть картинка, повёрнутых слоёв нет (рамка их не обрежет)
			local SetCover, Lite = require("SetCover"), require("LiteMode")
			local isOn = Lite.isOn
			for _, one in ipairs({ require("Economy").Sets, require("Economy").SealPacks }) do
				for _, set in ipairs(one) do
					for _, lite in ipairs({ true, false }) do
						Lite.isOn = function()
							return lite
						end
						local parts = {}
						for i = 1, #(set.parts or { 1 }) do
							parts[i] = { stage = "Dummy", icon = "seal" }
						end
						local cover = SetCover.new(find("LobbyShop", "List"), set.cover, { Size = UDim2.fromOffset(238, 165) }, parts)
						for t = 0, 12, 0.4 do
							cover.step(50 + t)
						end
						for _, layer in ipairs(cover.frame:GetChildren()) do
							if (layer.Rotation or 0) ~= 0 or layer.ClassName == "ImageLabel" and (layer.Image or "") == "" then
								bad("обложка " .. set.id .. ": слой " .. layer.Name)
							end
						end
						cover.destroy()
					end
				end
			end
			Lite.isOn = isOn
			if rows ~= #require("Economy").Sets + #require("Economy").SealPacks then
				bad("наборов на вкладке: " .. rows)
			end
		end
		find("LobbyShop", "Tab_weapon").Activated:__fire()
		find("LobbyShop", "Close").Activated:__fire()
		-- начальный квест замка: разговор, договор, ключи, стол управляющего и карточка задания
		do
			local Request = RS.HomeBaseRemotes.Request
			localPlayer.UserId, localPlayer.DisplayName = 77, "Очень Длинное Имя 20"
			local function page(when)
				local w, body = find("HomeQuest", "Window"), find("HomeQuest", "Body")
				if not shown(w) then
					bad(when .. ": окно не открылось")
					return
				end
				inside(w, when)
				finger(find("HomeQuest", "Close"), when .. ", закрытие", 44)
				finger(find("HomeQuest", "Main"), when .. ", главная кнопка", 36)
				local lines = 0
				for line in string.gmatch(body.Text .. "\n", "(.-)\n") do
					lines += math.max(1, math.ceil(utf8.len(line) * body.TextSize * 0.56 / body.Size.X.Offset))
				end
				if lines * body.TextSize * 1.2 > body.Size.Y.Offset then
					bad(string.format("%s: текст не влезает, строк %d", when, lines))
				end
				for _, name in ipairs({ "Main", "Second" }) do
					local b = find("HomeQuest", name)
					if shown(b) and utf8.len(b.Text) * b.TextSize * 0.6 > 2 * b.Size.X.Offset then
						bad(when .. ": не влезает «" .. b.Text .. "»")
					end
				end
				find("HomeQuest", "Close").Activated:__fire()
			end
			local keep = fakeProfile.base
			local function quest(q, works, open, coins, status, bare)
				fakeProfile.base = table.clone(keep)
				fakeProfile.base.quests = { Kingdom = q ~= "" and q or open and "free" or nil }
				fakeProfile.base.built = {}
				fakeProfile.base.castles = works and { Kingdom = { coins = coins or 1240, bank = 40, since = 0, extra = 30, sawmill = true, quarry = works > 1 or nil } } or {}
				if bare then -- зданий ещё нет, склад только что опустел: на первое здание одного склада мало
					local k = fakeProfile.base.castles.Kingdom
					k.bank, k.extra, k.since = 0, 0, math.huge
				end
				RS.ProfileRemotes.Snapshot.OnClientEvent:__fire({ profile = fakeProfile, status = status or "ok" })
			end
			for _, c in ipairs({ { "", nil, false }, { "", nil, true }, { "sail" }, { "signed", 1 }, { "done", 2 } }) do
				quest(c[1], c[2], c[3])
				game:GetService("ProximityPromptService").PromptTriggered:__fire({ Name = "QuestTalk" }, localPlayer)
				page("разговор с управляющим, шаг «" .. c[1] .. "»")
			end
			-- окно гоблина и «Мой замок» не лежат друг на друге, лавка тоже закрывается
			do
				local castle = find("HomeBaseUI", "CastlePicker")
				castle.Visible, pg.LobbyShop.Enabled = true, true
				game:GetService("ProximityPromptService").PromptTriggered:__fire({ Name = "QuestTalk" }, localPlayer)
				if castle.Visible or pg.LobbyShop.Enabled or not shown(find("HomeQuest", "Window")) then
					bad("окно гоблина открылось поверх другого окна")
				end
				castle.Visible = true
				if find("HomeQuest", "Window").Visible then
					bad("«Мой замок» открылся под окном гоблина")
				end
				castle.Visible = false
			end
			-- купили в лавке новую базу: у гоблина её квест
			quest("done", 2)
			for _, race in ipairs({ "Midnight", "Temple", "Pirates" }) do
				fakeProfile.base.owned = { [race] = true }
				RS.ProfileRemotes.Snapshot.OnClientEvent:__fire({ profile = fakeProfile, status = "ok" })
				game:GetService("ProximityPromptService").PromptTriggered:__fire({ Name = "QuestTalk" }, localPlayer)
				if not string.find(find("HomeQuest", "Body").Text, "купили новую базу", 1, true) then
					bad("у гоблина нет квеста купленной базы " .. race)
				end
				page("квест базы " .. race)
				lobbyCard("квест базы " .. race, {})
				local t = find("HomeQuestCard", "StepText")
				if utf8.len(t.Text) * 11 * 0.56 > 2.6 * select(3, rect(t)) then
					bad("карточка квеста: не влезает «" .. t.Text .. "»")
				end
			end
			-- квесты сданы: карточка в лобби зовёт в замок, только когда там есть что сделать
			do
				local t, head = find("HomeQuestCard", "StepText"), find("HomeQuestCard", "StepTitle")
				local shifted = os
				os = plainOs -- склад замка не должен успеть наполниться
				for _, c in ipairs({ { coins = 3, want = " монет, доход +" }, { coins = 5000, want = "монет хватает, постройте" } }) do
					quest("done", 2, nil, c.coins)
					fakeProfile.base.owned = {}
					fakeProfile.base.castles.Kingdom.bank, fakeProfile.base.castles.Kingdom.since = 200, math.huge -- склад ещё не полон
					RS.ProfileRemotes.Snapshot.OnClientEvent:__fire({ profile = fakeProfile, status = "ok" })
					lobbyCard("дела в замке", {})
					local _, _, w = rect(t)
					local tail = utf8.len(string.match(t.Text, ":.*")) + 2 -- у дорогих зданий числа длиннее
					for _, race in ipairs({ "Kingdom", "Midnight", "Temple", "Pirates" }) do
						for _, p in ipairs(require("HomeWorlds").get(race).plots) do
							if (utf8.len(p.name) + tail) * 11 * 0.56 > 2.6 * w then
								bad("карточка дел в замке: не влезет «" .. p.name .. "»")
							end
						end
					end
					if not string.find(t.Text, c.want, 1, true) or utf8.len(head.Text) * 10 * 0.6 > select(3, rect(head)) then
						bad("карточка дел в замке: «" .. head.Text .. "» / «" .. t.Text .. "»")
					end
				end
				os = shifted
				-- те же условия, что в lobbyCard, но карточки быть не должно: монеты ещё копятся или на экране надпись дня
				local castle = workspace:FindFirstChild("LobbyCastle")
				local holder = castle or Instance.new("Model")
				local g, feet = Instance.new("Model"), Instance.new("Part")
				holder.Name, holder.Parent = "LobbyCastle", workspace
				g.Name, feet.Name, feet.CFrame = "QuestGoblin", "Counter", CFrame.new(1500, 60, 0)
				feet.Parent, g.Parent = g, holder
				local was = localPlayer:GetAttribute("TutorialDone")
				localPlayer:SetAttribute("TutorialDone", true)
				local card = find("HomeQuestCard", "Step")
				quest("done", 2, nil, 3, nil, true)
				fakeProfile.base.owned = {}
				RS.ProfileRemotes.Snapshot.OnClientEvent:__fire({ profile = fakeProfile, status = "ok" })
				heartbeat:__fire(1)
				if shown(card) then
					bad("карточка дел в замке видна, хотя делать там нечего")
				end
				quest("sail")
				localPlayer:SetAttribute("EntryNote", true)
				heartbeat:__fire(1)
				if shown(card) then
					bad("карточка квеста лежит под надписью дня")
				end
				localPlayer:SetAttribute("EntryNote", nil)
				heartbeat:__fire(1)
				if not shown(find("BattleUI", "Status")) and not shown(card) then
					bad("карточка квеста не вернулась после надписи дня")
				end
				g:Destroy()
				if not castle then
					holder:Destroy()
				end
				localPlayer:SetAttribute("TutorialDone", was)
				quest("done", 2)
				heartbeat:__fire(1)
			end
			-- всё построено или полон склад другой базы: карточка зовёт собрать доход и называет остров
			for _, c in ipairs({ { "Kingdom", "Остров Королевства: склад полон" }, { "Pirates", "Остров пиратов: склад полон" } }) do
				quest("done", 2, nil, 3, nil, true)
				fakeProfile.base.owned, fakeProfile.base.race = { Pirates = true }, "Kingdom"
				fakeProfile.base.quests = { Kingdom = "done", Pirates = "done" }
				for _, p in ipairs(require("HomeWorlds").get("Kingdom").plots) do
					fakeProfile.base.built["Kingdom." .. p.id] = true
				end
				fakeProfile.base.castles[c[1]] = { coins = 3, bank = 100000, since = 0, extra = 0, sawmill = true, quarry = true }
				RS.ProfileRemotes.Snapshot.OnClientEvent:__fire({ profile = fakeProfile, status = "ok" })
				lobbyCard("полный склад " .. c[1], {})
				if not string.find(find("HomeQuestCard", "StepText").Text, c[2], 1, true) then
					bad("полный склад " .. c[1] .. ": «" .. find("HomeQuestCard", "StepText").Text .. "»")
				end
				game:GetService("ProximityPromptService").PromptTriggered:__fire({ Name = "QuestTalk" }, localPlayer)
				page("разговор с управляющим, полный склад")
			end
			-- обе базы: полный склад Пиратов важнее неполного и стройки в Королевстве; новая цель разворачивает карточку
			do
				local g, feet, lobby = Instance.new("Model"), Instance.new("Part"), Instance.new("Model")
				local real = workspace:FindFirstChild("LobbyCastle")
				if real then
					real.Name = "LobbyCastleOff"
				end
				g.Name, feet.Name, lobby.Name = "QuestGoblin", "Counter", "LobbyCastle"
				feet.CFrame, feet.Parent, g.Parent, lobby.Parent = CFrame.new(1500, 60, 0), g, lobby, workspace
				local was = localPlayer:GetAttribute("TutorialDone")
				localPlayer:SetAttribute("TutorialDone", true)
				local card, head, t = find("HomeQuestCard", "Step"), find("HomeQuestCard", "StepTitle"), find("HomeQuestCard", "StepText")
				local line = find("BattleUI", "Status")
				local lineWas = line.Visible
				local hero = localPlayer.Character:FindFirstChild("HumanoidRootPart")
				local spotWas = hero.CFrame
				-- панель «Перед боем» и строка поиска прячут карточку: выходим из круга и убираем «Поиск остановлен»
				hero.CFrame = CFrame.new(1500, 60, 60)
				heartbeat:__fire(1)
				line.Visible = false
				local function castles(coins, bank, pirates)
					quest("done", 2, nil, coins)
					fakeProfile.base.owned, fakeProfile.base.race = { Pirates = true }, "Kingdom"
					fakeProfile.base.quests = { Kingdom = "done", Pirates = "done" }
					fakeProfile.base.castles.Kingdom = { coins = coins, bank = bank, since = math.huge, extra = 0, sawmill = true, quarry = true }
					fakeProfile.base.castles.Pirates = { coins = 3, bank = pirates, since = math.huge, extra = 0, sawmill = true, quarry = true }
					RS.ProfileRemotes.Snapshot.OnClientEvent:__fire({ profile = fakeProfile, status = "ok" })
					heartbeat:__fire(1)
				end
				for _, c in ipairs({
					{ 3, 36, 100000, "Замок: соберите доход", "Остров пиратов" },
					{ 5000, 0, 100000, "Замок: соберите доход", "Остров пиратов" },
					{ 5000, 100000, 100000, "Замок: соберите доход", "Остров Королевства: склад полон" },
					{ 5000, 0, 0, "Замок: можно строить", "постройте" },
				}) do
					castles(c[1], c[2], c[3])
					if not shown(card) or head.Text ~= c[4] or not string.find(t.Text, c[5], 1, true) then
						bad("две базы: «" .. head.Text .. "» / «" .. t.Text .. "»")
					end
				end
				castles(3, 100000, 100000)
				find("HomeQuestCard", "Tap").Activated:__fire()
				heartbeat:__fire(1)
				local folded = not t.Visible
				castles(3, 0, 100000)
				if not folded or not t.Visible then
					bad("карточка не развернулась для другого замка")
				end
				-- то же с квестом: шаг один, остров другой
				for i, race in ipairs({ "Kingdom", "Pirates" }) do
					quest("done", 2)
					fakeProfile.base.owned = { Pirates = true }
					fakeProfile.base.quests = { Kingdom = "done", Pirates = "done", [race] = "sail" }
					RS.ProfileRemotes.Snapshot.OnClientEvent:__fire({ profile = fakeProfile, status = "ok" })
					heartbeat:__fire(1)
					if not shown(card) or not t.Visible then
						bad("карточка квеста не развернулась: " .. race)
					end
					if i == 1 then
						find("HomeQuestCard", "Tap").Activated:__fire()
					end
				end
				line.Visible = lineWas
				hero.CFrame = spotWas
				lobby:Destroy()
				if real then
					real.Name = "LobbyCastle"
				end
				localPlayer:SetAttribute("TutorialDone", was)
			end
			quest("done", 2)
			-- опоздавшее сообщение: игрок уже не в замке, окно не открывается
			for _, kind in ipairs({ "contract", "keys", "desk", "questDone" }) do
				find("HomeQuest", "Window").Visible = false
				Request.OnClientEvent:__fire({ popup = { kind = kind } })
				if find("HomeQuest", "Window").Visible then
					bad("окно замка открылось не в замке: " .. kind)
				end
			end
			localPlayer:SetAttribute("InHomeBase", true)
			localPlayer:SetAttribute("HomeOrigin", CFrame.new(0, 12, -1800))
			for _, kind in ipairs({ "contract", "keys", "desk", "questDone" }) do
				Request.OnClientEvent:__fire({ popup = { kind = kind } })
				if pg:FindFirstChild("HomeTour") and pg.HomeTour.Enabled then
					find("HomeTour", "Skip").Activated:__fire() -- после облёта открывается последнее окно
				end
				page("окно " .. kind)
			end
			fakeProfile.base.built = { ["Kingdom.mill"] = true } -- обмен открыт
			Request.OnClientEvent:__fire({ popup = { kind = "desk" } })
			page("окно desk, обмен открыт")
			-- карточка задания в своём замке рядом с плашкой замка
			local origin = CFrame.new(0, 12, -1800)
			local bases = Instance.new("Folder")
			bases.Name = "HomeBases"
			local base = Instance.new("Model")
			base.Name = "HomeBase_" .. tostring(localPlayer.UserId)
			base:SetAttribute("Origin", origin)
			base:SetAttribute("DeskAt", Vector3.new(0, 3, 0))
			base:SetAttribute("SawmillAt", Vector3.new(122, 3, -66))
			base:SetAttribute("QuarryAt", Vector3.new(-122, 3, -66))
			base:SetAttribute("ReportAt", Vector3.new(-84, -1, -175))
			base.Parent = bases
			bases.Parent = workspace
			localPlayer:SetAttribute("InHomeBase", true)
			localPlayer:SetAttribute("HomeRace", "Kingdom")
			localPlayer:SetAttribute("HomeOrigin", origin)
			local root = localPlayer.Character:FindFirstChild("HumanoidRootPart")
			localPlayer.Character.PrimaryPart = root
			root.CFrame = origin * CFrame.new(-84, -2, -172)
			Request.OnClientEvent:__fire({ inside = true, owner = localPlayer.UserId, ownerName = "Игрок", race = "Kingdom", myRace = "Kingdom", residents = {}, players = {} })
			-- в замке плашка сначала закрыта: на экране только «Замок» и «В лобби», раньше она закрывала полэкрана телефона
			do
				local bar, open, leave = find("HomeBaseUI", "HomeBar"), find("HomeBaseUI", "BarButton"), find("HomeBaseUI", "LeaveHomeButton")
				local function enter(race, mine)
					Request.OnClientEvent:__fire({ inside = true, owner = mine and localPlayer.UserId or 5, ownerName = "Очень Длинное Имя 20", race = race, myRace = race, residents = {}, players = {} })
				end
				for _, race in ipairs({ "Kingdom", "Midnight", "Temple", "Pirates" }) do
					for _, mine in ipairs({ true, false }) do
						local when = "замок " .. race .. (mine and "" or ", гость")
						Request.OnClientEvent:__fire({ inside = false, race = race, myRace = race, residents = {}, players = {} })
						enter(race, mine)
						if shown(bar) or not shown(open) or not shown(leave) then
							bad(when .. ": плашка открыта сразу или нет кнопок")
						end
						open.MouseButton1Click:__fire()
						if not shown(bar) then
							bad(when .. ": плашка не открылась")
						end
						inside(bar, when .. ", плашка")
						local list = { { open, "«Замок»" }, { leave, "«В лобби»" }, { bar, "плашка" }, { find("HomeQuestCard", "Step"), "карточка задания" } }
						apart(list)
						for _, d in ipairs(bar:GetChildren()) do
							if d.ClassName == "TextLabel" then
								textFits(d, when .. ", заголовок")
							elseif d.ClassName == "TextButton" and shown(d) then
								inside(d, when .. ", «" .. d.Text .. "»")
								finger(d, when .. ", «" .. d.Text .. "»", 44)
								if not d:GetAttribute("StackIcon") or utf8.len(d.Text) * d.TextSize * 0.62 > d.Size.X.Offset then
									bad(when .. ": кнопка без иконки или надпись не влезает «" .. d.Text .. "»")
								end
							end
						end
						finger(open, "«Замок»", 44)
						finger(leave, "«В лобби»", 44)
						enter(race, mine) -- обновление от сервера плашку не закрывает
						if not shown(bar) then
							bad(when .. ": плашка закрылась сама")
						end
						open.MouseButton1Click:__fire()
						if shown(bar) then
							bad(when .. ": плашка не закрывается")
						end
					end
				end
				enter("Kingdom", true)
				open.MouseButton1Click:__fire()
				find("HomeBaseUI", "EditButton").MouseButton1Click:__fire()
				if shown(bar) then
					bad("плашка осталась под окном «Жители и замок»")
				end
				Request.OnClientEvent:__fire({ inside = false, race = "Kingdom", myRace = "Kingdom", residents = {}, players = {} })
				enter("Kingdom", true)
			end
			-- окна управляющего на пристани и свободных мест
			local Prompts = game:GetService("ProximityPromptService")
			for _, c in ipairs({ { "sail" }, { "signed" }, { "signed", 2 }, { "done", 2 } }) do
				quest(c[1], c[2])
				Prompts.PromptTriggered:__fire({ Name = "QuestReport" }, localPlayer)
				page("управляющий на пристани, шаг «" .. c[1] .. "»")
			end
			localPlayer:SetAttribute("HomeRace", "Midnight")
			if find("HomeQuest", "Window").Visible then
				bad("окно прежней базы осталось после смены базы")
			end
			for _, race in ipairs({ "Kingdom", "Midnight", "Temple", "Pirates" }) do
				localPlayer:SetAttribute("HomeRace", race)
				for _, p in ipairs(require("HomeWorlds").get(race).plots) do
					local prompt = Instance.new("ProximityPrompt")
					prompt.Name = "PlotPrompt"
					prompt:SetAttribute("Plot", p.id)
					Prompts.PromptTriggered:__fire(prompt, localPlayer)
					page("место " .. race .. "." .. p.id)
				end
			end
			localPlayer:SetAttribute("HomeRace", "Kingdom")
			-- облёт: окна прячутся и возвращаются, камера отдана обратно, в конце окно «Замок работает»
			Request.OnClientEvent:__fire({ popup = { kind = "questDone" } })
			local step = game:GetService("RunService").RenderStepped
			step:__fire(0.1)
			if not pg.HomeTour.Enabled or pg.HomeQuest.Enabled or not root.Anchored then
				bad("облёт острова не начался")
			end
			finger(find("HomeTour", "Skip"), "облёт, пропустить", 44)
			for _ = 1, 100 do
				step:__fire(0.2)
			end
			if pg.HomeTour.Enabled or not pg.HomeQuest.Enabled or root.Anchored then
				bad("облёт острова не закончился")
			end
			page("после облёта")
			-- редактор обликов: фасад, стрелки, примерка, покупка, интерьер, выход
			do
				local Shop = RS.LobbyShopRemotes.Request
				local CS = game:GetService("CollectionService")
				local bases = Instance.new("Folder")
				bases.Name = "HomeBases"
				bases.Parent = workspace
				local base = Instance.new("Model")
				base.Parent = bases
				local made = {}
				lookModels()
				local wait = task.wait
				task.wait = function() end -- прогрев картинок облика (LookDraw) здесь мгновенный
				for i, id in ipairs({ "Tavern", "Stable", "Citadel" }) do
					local m = Instance.new("Model")
					m.Name = id
					m:SetAttribute("Look", "Kingdom_" .. id)
					m:SetAttribute("LookFrame", CFrame.new(i * 40, 12, -1800))
					m:SetAttribute("LookSize", Vector3.new(20, 27, 19))
					if id ~= "Stable" then
						m:SetAttribute("InteriorFrame", CFrame.new(i * 40, 12, -1800))
						m:SetAttribute("InteriorSize", Vector3.new(13, 9, 12))
					end
					for _, name in ipairs({ "HD", "Interior" }) do
						local inner = Instance.new("Model")
						inner.Name = name
						inner.Parent = m
					end
					m.Parent = base
					CS:AddTag(m, "LookHouse")
					made[id] = m
				end
				local wall = Instance.new("Part") -- стена двора перед харчевней
				wall.Size, wall.CFrame = Vector3.new(60, 40, 1), CFrame.new(40, 32, -1785)
				wall.LocalTransparencyModifier = 0
				wall.Parent = base
				local camera = workspace.CurrentCamera
				camera.FieldOfView, camera.CameraType = 70, Enum.CameraType.Custom
				local sealsWas, ownedWas = fakeProfile.currencies.seals, fakeProfile.shop.owned
				fakeProfile.currencies.seals, fakeProfile.shop.owned = 340, {}
				localPlayer:SetAttribute("HomeRace", "Kingdom")
				local ui = pg.ArchitectUI
				local function el(name)
					return find("ArchitectUI", name)
				end
				local function look(where, arrows)
					for _, name in ipairs({ "Head", "Seals", "Close", "Panel", "Left", "Right", "Plain", "Extra", "Put", "BuySeals", "BuyRobux", "Note", "Switch" }) do
						inside(el(name), "редактор, " .. where .. ", " .. name)
					end
					for _, name in ipairs({ "Close", "Left", "Right", "Plain", "Extra", "Put", "BuySeals", "BuyRobux", "Switch" }) do
						finger(el(name), "редактор, " .. where .. ", " .. name, 34)
					end
					apart({ { el("Head"), "название здания" }, { el("Seals"), "печати" }, { el("Close"), "выход" }, { el("Panel"), "панель обликов" },
						{ el("Left"), "стрелка влево" }, { el("Right"), "стрелка вправо" } })
					apart({ { el("Plain"), "обычный облик" }, { el("Extra"), "новый облик" }, { el("BuySeals"), "купить за печати" },
						{ el("BuyRobux"), "купить за Robux" }, { el("Note"), "подсказка" }, { el("Switch"), "переход" } })
					apart({ { el("Extra"), "новый облик" }, { el("Put"), "«Поставить»" }, { el("Note"), "подсказка" } })
					if shown(el("Left")) ~= arrows or shown(el("Right")) ~= arrows then
						bad("редактор, " .. where .. ": стрелки зданий " .. (arrows and "пропали" or "видны"))
					end
				end
				Request.OnClientEvent:__fire({ popup = { kind = "architect" } })
				if not ui.Enabled or pg.HomeQuest.Enabled or not root.Anchored then
					bad("редактор обликов не открылся")
				end
				for _ = 1, 2 do -- от первого здания списка до харчевни
					if el("Title").Text ~= "Харчевня" then
						el("Right").Activated:__fire()
						step:__fire(0.1)
					end
				end
				if el("Title").Text ~= "Харчевня" then
					bad("стрелка не привела к харчевне")
				end
				local side = wall.CFrame:PointToObjectSpace(camera.CFrame.Position).Z * wall.CFrame:PointToObjectSpace(made.Tavern:GetAttribute("LookFrame").Position).Z
				if side < 0 and wall.LocalTransparencyModifier ~= 1 then
					bad("камера за стеной двора, а стена не спрятана")
				end
				look("фасад", true)
				-- главная башня с самым широким вторым фасадом видна целиком левее панели
				do
					for _ = 1, 3 do
						if el("Title").Text ~= "Цитадель" then
							el("Right").Activated:__fire()
							step:__fire(1)
							step:__fire(1)
							for _ = 1, 10 do
								step:__fire(0.1)
							end
						end
					end
					local size = require("BuildingLooks").Extra.facade_Kingdom_Citadel.size
					local cam, ta = camera.CFrame, math.tan(math.rad(camera.FieldOfView) / 2)
					local wide = ta * camera.ViewportSize.X / camera.ViewportSize.Y
					local edge = rect(el("Panel")) / W * 2 - 1
					local lo, hi = math.huge, -math.huge
					for _, x in ipairs({ -0.5, 0.5 }) do
						for _, z in ipairs({ -0.5, 0.5 }) do
							local q = cam:PointToObjectSpace((made.Citadel:GetAttribute("LookFrame") * CFrame.new(x * size[1], 2, z * size[3])).Position)
							lo, hi = math.min(lo, q.X / -q.Z / wide), math.max(hi, q.X / -q.Z / wide)
						end
					end
					print(string.format("-- башня в кадре %dx%d: %.2f..%.2f, панель с %.2f, угол %.0f", W, H, lo, hi, edge, camera.FieldOfView))
					if el("Title").Text ~= "Цитадель" or lo < -1 or hi > edge + 0.02 then
						bad(string.format("редактор: %s срезана: %.2f..%.2f, панель с %.2f", el("Title").Text, lo, hi, edge))
					end
					for _ = 1, 3 do
						if el("Title").Text ~= "Харчевня" then
							el("Right").Activated:__fire()
							step:__fire(1)
						end
					end
				end
				el("Extra").Activated:__fire()
				if not made.Tavern:FindFirstChild("Look_facade") or not shown(el("BuySeals")) or shown(el("Put")) or not shown(el("BuyRobux")) then
					bad("примерка нового фасада не работает")
				end
				look("примерка", true)
				-- тестовый режим владельца: окно оплаты Robux не открывается даже с настоящим номером товара
				do
					local Client, Products, Market = require("ProfileClient"), require("ShopProducts"), game:GetService("MarketplaceService")
					local was, prompt, asked = Client.test, Market.PromptProductPurchase, 0
					Market.PromptProductPurchase = function()
						asked += 1
					end
					Products.facade_Kingdom_Tavern = 123
					Client.test = true
					el("BuyRobux").Activated:__fire()
					local inTest = asked
					look("тестовый режим", true)
					Client.test = false
					el("BuyRobux").Activated:__fire()
					if inTest ~= 0 or asked ~= 1 then
						bad(string.format("оплата Robux: в тестовом режиме окон %d, в обычном %d", inTest, asked - inTest))
					end
					Client.test, Products.facade_Kingdom_Tavern, Market.PromptProductPurchase = was, 0, prompt
				end
				-- покупка: запрос, ответ сервера, облик стоит
				local before = #__FIRED
				el("BuySeals").Activated:__fire()
				local sent = __FIRED[before + 1] and __FIRED[before + 1].data
				if not sent or sent[1] ~= "buy" or sent[2] ~= "facade_Kingdom_Tavern" or sent[5] ~= 300 then
					bad("редактор не отправил покупку")
				else
					fakeProfile.shop.owned[sent[2]], fakeProfile.base.buildings[sent[2]] = true, true
					Shop.OnClientEvent:__fire({ ok = true, text = "Харчевня: Охотничий дом", request = sent[4] })
				end
				if shown(el("BuySeals")) or not made.Tavern:FindFirstChild("Look_facade") then
					bad("после покупки облик не стоит")
				end
				el("Plain").Activated:__fire()
				if made.Tavern:FindFirstChild("Look_facade") or not shown(el("Put")) then
					bad("обычный облик не вернуть")
				end
				look("вернуть обычный", true)
				el("Right").Activated:__fire()
				step:__fire(0.1)
				if el("Title").Text ~= "Конюшня" or shown(el("Switch")) or not shown(el("Extra")) or not made.Tavern:FindFirstChild("Look_facade") then
					bad("стрелка не привела к конюшне без комнаты")
				end
				look("конюшня", true)
				el("Left").Activated:__fire()
				el("Switch").Activated:__fire()
				if made.Tavern:GetAttribute("LookEditing") ~= "interior" or wall.LocalTransparencyModifier ~= 0 then
					bad("интерьер не открылся")
				end
				el("Extra").Activated:__fire()
				if not made.Tavern:FindFirstChild("Look_interior") then
					bad("примерка интерьера не работает")
				end
				look("интерьер", false)
				-- осмотреться: ведём от свободного места, а с панели камера не двигается
				local UIS = game:GetService("UserInputService")
				local function dragged(x)
					local was = camera.CFrame.LookVector
					local touch = { UserInputType = Enum.UserInputType.Touch, Position = Vector3.new(x, 200, 0), Delta = Vector3.new(80, 0, 0) }
					UIS.InputBegan:__fire(touch, true)
					touch.Position += Vector3.new(80, 0, 0)
					UIS.InputChanged:__fire(touch, true)
					UIS.InputEnded:__fire(touch, true)
					return (camera.CFrame.LookVector - was).Magnitude
				end
				local panelX = rect(el("Panel"))
				el("Panel").AbsolutePosition = Vector2.new(panelX, 0) -- заглушка места не считает
				local free, onPanel = dragged(120), dragged(panelX + 20)
				el("Panel").AbsolutePosition = nil
				if free < 0.2 or onPanel > 0.001 then
					bad(string.format("в комнате не осмотреться: %.2f, с панели %.2f", free, onPanel))
				end
				el("Close").Activated:__fire()
				if ui.Enabled or not pg.HomeQuest.Enabled or root.Anchored or made.Tavern:FindFirstChild("Look_interior")
					or made.Tavern:GetAttribute("LookEditing") or camera.FieldOfView ~= 70 then
					bad("редактор не закрылся начисто")
				end
				fakeProfile.currencies.seals, fakeProfile.shop.owned, fakeProfile.base.buildings = sealsWas, ownedWas, {}
				for _, m in pairs(made) do
					CS:RemoveTag(m, "LookHouse")
				end
				bases:Destroy()
				task.wait = wait
			end
			-- в замке: склад полон и на здание хватает: сначала собрать доход, после сбора строить
			for _, c in ipairs({ { 100000, "Склад полон, соберите монеты: 100000" }, { 0, "монет хватает, постройте" } }) do
				quest("done", 2, nil, 5000)
				fakeProfile.base.castles.Kingdom.bank, fakeProfile.base.castles.Kingdom.since = c[1], math.huge
				RS.ProfileRemotes.Snapshot.OnClientEvent:__fire({ profile = fakeProfile, status = "ok" })
				heartbeat:__fire(1)
				if not string.find(find("HomeQuestCard", "StepText").Text, c[2], 1, true) then
					bad("цель в замке: «" .. find("HomeQuestCard", "StepText").Text .. "» вместо «" .. c[2] .. "»")
				end
			end
			-- шаги квеста, тот же шаг у прежнего игрока со стоящей лесопилкой, цели после квеста: копить, собрать, построить
			for _, c in ipairs({ { "sail" }, { "signed" }, { "signed", 2 }, { "sawmill", 2 }, { "quarry", 2 },
				{ "done", 2, coins = 3 }, { "done", 2, coins = 3, bare = true }, { "done", 2, coins = 5000 } }) do
				quest(c[1], c[2], nil, c.coins, c.status, c.bare)
				root.CFrame = origin * (c[2] and CFrame.new(100, 3, 0) or CFrame.new(-84, -2, -172))
				heartbeat:__fire(1)
				local card = find("HomeQuestCard", "Step")
				if not shown(card) then
					bad("нет карточки задания на шаге " .. c[1])
				end
				inside(card, "карточка задания")
				apart({ { card, "карточка задания" }, { find("HomeBaseUI", "LeaveHomeButton"), "кнопки замка" } })
				local head, far = find("HomeQuestCard", "StepTitle"), find("HomeQuestCard", "Distance")
				-- касание сворачивает карточку до стрелки с расстоянием и раскрывает обратно
				local _, _, w1, h1 = rect(card)
				find("HomeQuestCard", "Tap").Activated:__fire()
				local _, _, w2, h2 = rect(card)
				if w2 * h2 > 0.3 * w1 * h1 or shown(head) or not shown(far) or not shown(find("HomeQuestCard", "Pointer")) then
					bad("карточка задания не сворачивается")
				end
				inside(card, "свёрнутая карточка задания")
				finger(card, "свёрнутая карточка задания", 44)
				apart({ { card, "свёрнутая карточка задания" }, { find("HomeBaseUI", "LeaveHomeButton"), "«В лобби»" } })
				find("HomeQuestCard", "Tap").Activated:__fire()
				if not shown(head) then
					bad("карточка задания не раскрылась")
				end
				if utf8.len(head.Text) * 10 * 0.6 > select(3, rect(head)) then
					bad("карточка задания: не влезает «" .. head.Text .. "»")
				end
				if not shown(far) or not string.find(far.Text, "%d м") then
					bad("карточка задания: нет расстояния на шаге " .. c[1])
				end
				print("-- карточка: " .. head.Text .. " / " .. find("HomeQuestCard", "StepText").Text .. " / " .. far.Text)
				local t = find("HomeQuestCard", "StepText")
				local _, _, w = rect(t)
				if utf8.len(t.Text) * 11 * 0.56 > 2.6 * w then -- мельче 14 буквы только на узком экране, там три строки
					bad("карточка задания: не влезает «" .. t.Text .. "»")
				end
				if c.bare then
					if not string.find(t.Text, "соберите 48, потом ещё 69", 1, true) then
						bad("карточка обещает срок без учёта склада: " .. t.Text)
					end
					local tail = utf8.len(string.match(t.Text, ":.*")) + 3 -- у дорогих зданий числа длиннее
					for _, race in ipairs({ "Kingdom", "Midnight", "Temple", "Pirates" }) do
						for _, p in ipairs(require("HomeWorlds").get(race).plots) do
							if (utf8.len(p.name) + tail) * 11 * 0.56 > 2.6 * w then
								bad("карточка задания: не влезет «" .. p.name .. "»")
							end
						end
					end
				end
				-- пунктир идёт по прямой от героя до цели
				heartbeat:__fire(0.01)
				local trail = workspace.HomeQuestMarks:FindFirstChild("Trail")
				local near, last, count = math.huge, math.huge, 0
				local target = workspace.HomeQuestMarks:FindFirstChildWhichIsA("BasePart") -- точка «Сюда» в пяти стадах над целью
				for _, p in ipairs(workspace.HomeQuestMarks:GetChildren()) do
					target = p:FindFirstChild("Here") and p or target
				end
				local to = target and target.Position - Vector3.new(0, 5, 0) or root.Position
				for _, p in ipairs(trail and trail:GetChildren() or {}) do
					if p:IsA("BasePart") then
						local a, b = (p.Position - root.Position).Magnitude, (p.Position - to).Magnitude
						count, near, last = count + 1, math.min(near, a), math.min(last, b)
						if a + b > (to - root.Position).Magnitude + 0.1 then
							bad("штрих пунктира в стороне от прямой на шаге " .. c[1])
						end
					end
				end
				if count < 3 or near > 14 or last > 12 then
					bad(string.format("пунктир не доходит на шаге %s: штрихов %d, от героя %.0f, до цели %.0f", c[1], count, near, last))
				end
			end
			-- временный прогресс: вместо задания просьба подождать, без стрелок и расстояния
			quest("signed", nil, nil, nil, "readonly")
			heartbeat:__fire(1)
			heartbeat:__fire(0.01)
			do
				local t = find("HomeQuestCard", "StepText")
				local _, _, w = rect(t)
				if not shown(t) or not string.find(t.Text, "только осмотреть", 1, true) or shown(find("HomeQuestCard", "Distance")) or shown(find("HomeQuestCard", "Pointer")) then
					bad("на временном прогрессе карточка зовёт выполнять задание")
				end
				if utf8.len(t.Text) * 11 * 0.56 > 2.6 * w then
					bad("карточка задания: не влезает «" .. t.Text .. "»")
				end
				local marks = workspace:FindFirstChild("HomeQuestMarks")
				if marks and #marks:GetChildren() > 0 then
					bad("на временном прогрессе остался пунктир")
				end
			end
			quest("done", 2, nil, 3)
			heartbeat:__fire(1)
			-- окна замка, лавка, коллекция, статистика и управляющий: открылось одно, остальные закрылись; карточка их не закрывает
			local castle = find("HomeBaseUI", "CastlePicker")
			local all = { { castle, "Visible" }, { find("HomeQuest", "Window"), "Visible" }, { pg.LobbyShop, "Enabled" }, { pg.Collection, "Enabled" }, { pg.Stats, "Enabled" } }
			local questCard = find("HomeQuestCard", "Step")
			for _, first in ipairs(all) do
				for _, second in ipairs(all) do
					if first ~= second then
						first[1][first[2]] = true
						second[1][second[2]] = true
						if first[1][first[2]] or not second[1][second[2]] then
							bad("окно " .. second[1].Name .. " открылось поверх " .. first[1].Name)
						end
					end
				end
				first[1][first[2]] = true
				heartbeat:__fire(1)
				local holder = first[2] == "Enabled" and first[1] or first[1]:FindFirstAncestorOfClass("ScreenGui")
				if shown(questCard) and (require("UiFit").compact(holder) or pg.HomeQuestCard.DisplayOrder >= (holder.DisplayOrder or 0)) then
					bad("карточка задания лежит на окне " .. first[1].Name)
				end
				first[1][first[2]] = false
			end
			heartbeat:__fire(1)
			if not shown(questCard) then
				bad("карточка задания не вернулась после окон")
			end
			-- занятия у зданий: каждое начинается, помещается на экран и убирает за собой
			local human = localPlayer.Character:FindFirstChildOfClass("Humanoid") or Instance.new("Humanoid")
			human.MaxHealth, human.Health, human.WalkSpeed = 100, 100, 16
			human.Parent = localPlayer.Character
			local render = game:GetService("RunService").RenderStepped
			local plays = {}
			for _, race in ipairs({ "Kingdom", "Midnight", "Temple", "Pirates" }) do
				for _, plot in ipairs(require("HomeWorlds").get(race).plots) do
					if plot.work then
						table.insert(plays, { race = race, plot = plot })
						for _, r in ipairs(plot.work.results or {}) do
							if utf8.len(r) * 14 * 0.56 > 2 * 280 then
								bad("занятие " .. plot.id .. ": не влезает «" .. r .. "»")
							end
						end
					end
				end
			end
			for _, p in ipairs(plays) do
				localPlayer:SetAttribute("HomeRace", p.race)
				p = p.plot
				local prompt = Instance.new("ProximityPrompt")
				prompt.Name = "HomePlay"
				prompt:SetAttribute("Plot", p.id)
				game:GetService("ProximityPromptService").PromptTriggered:__fire(prompt, localPlayer)
				local panel, line = find("HomePlay", "Panel"), find("HomePlay", "Line")
				if not shown(panel) then
					bad("занятие " .. p.id .. " не началось")
				end
				inside(panel, "занятие " .. p.id)
				finger(find("HomePlay", "Leave"), "занятие " .. p.id .. ", выход", 44)
				if find("HomePlay", "Bar").Visible then
					apart({ { line, "строка занятия " .. p.id }, { find("HomePlay", "Bar"), "шкала" }, { find("HomePlay", "Act"), "кнопка" } })
				end
				for turn = 1, 60 do
					render:__fire(0.3)
					if turn % 5 == 0 and find("HomePlay", "Pad1").Visible then
						finger(find("HomePlay", "Pad4"), "занятие " .. p.id .. ", кнопка", 44)
						inside(find("HomePlay", "Pad4"), "занятие " .. p.id .. ", кнопка")
						find("HomePlay", "Pad" .. (turn // 5 % 4 + 1)).Activated:__fire()
					end
					if find("HomePlay", "Act").Visible then
						find("HomePlay", "Act").Activated:__fire()
					end
					if utf8.len(line.Text) * line.TextSize * 0.56 > 2 * (panel.Size.X.Offset - 20) then
						bad("занятие " .. p.id .. ": не влезает «" .. line.Text .. "»")
					end
				end
				heartbeat:__fire(1) -- карточка задания прячется на время занятия
				apart({ { panel, "занятие " .. p.id }, { find("HomeQuestCard", "Step"), "карточка задания" }, { find("HomeBaseUI", "LeaveHomeButton"), "кнопки замка" } })
				find("HomePlay", "Leave").Activated:__fire()
				if shown(panel) or human.WalkSpeed ~= 16 or human.Sit or workspace:FindFirstChild("HomePlayGate") or workspace:FindFirstChild("HomePlayShot") or root.Anchored then
					bad("занятие " .. p.id .. " не убрало за собой")
				end
			end
			-- занятие заканчивается само: хозяин сменил расу замка, герой погиб. Камера и герой отпущены
			local function play(id)
				localPlayer:SetAttribute("HomeRace", "Kingdom")
				local prompt = Instance.new("ProximityPrompt")
				prompt.Name = "HomePlay"
				prompt:SetAttribute("Plot", id)
				game:GetService("ProximityPromptService").PromptTriggered:__fire(prompt, localPlayer)
				return find("HomePlay", "Panel")
			end
			local function free(why)
				if shown(find("HomePlay", "Panel")) or root.Anchored or human.WalkSpeed ~= 16 or workspace.CurrentCamera.CameraType ~= Enum.CameraType.Custom then
					bad("занятие не закончилось: " .. why)
				end
			end
			if not shown(play("forge")) or not root.Anchored then
				bad("осмотр оружия не держит героя")
			end
			localPlayer:SetAttribute("HomeRace", "Pirates")
			free("хозяин сменил расу")
			play("forge")
			human.Died:__fire()
			free("герой погиб")
			-- скачка: над воротами не засчитывается, на земле засчитывается, после финиша скорость обычная
			local panel, line = play("stable"), find("HomePlay", "Line")
			local gate = workspace:FindFirstChild("HomePlayGate")
			root.CFrame = CFrame.new(gate.Position + Vector3.new(0, 100, 0))
			local before = gate.Position
			render:__fire(0.1)
			if gate.Position ~= before then
				bad("ворота скачки засчитаны в ста стадах над ними")
			end
			for _ = 1, 20 do
				if gate.Transparency < 1 then
					root.CFrame = CFrame.new(gate.Position - Vector3.new(0, 4, 0))
					render:__fire(0.1)
				end
			end
			if gate.Transparency ~= 1 or not string.find(line.Text, "Круг за") or human.WalkSpeed ~= 16 or not shown(panel) then
				bad("после финиша скачки скорость не вернулась: " .. line.Text)
			end
			find("HomePlay", "Leave").Activated:__fire()
			free("скачка пройдена")
			play("stable")
			root.CFrame = CFrame.new(workspace:FindFirstChild("HomePlayGate").Position)
			render:__fire(0.1)
			render:__fire(500)
			if human.WalkSpeed ~= 16 or not string.find(line.Text, "Время вышло") then
				bad("время скачки вышло, а скорость осталась")
			end
			find("HomePlay", "Leave").Activated:__fire()
			free("время скачки вышло")
			localPlayer:SetAttribute("HomeRace", "Kingdom")
			-- работники со скелетом: все восемь поз считаются и двигают кости, голова поворачивается к игроку
			local holder = Instance.new("Model")
			holder:SetAttribute("Plot", "test")
			holder.Parent = base
			local bones = {}
			root.CFrame = origin * CFrame.new(-6, 3, -6)
			workspace.CurrentCamera.CFrame = origin
			for _, look in ipairs({ "Forge", "Tavern", "Stable", "Market", "Winery", "Chapel", "Mill", "Lighthouse" }) do
				local site = Instance.new("Model")
				site:SetAttribute("HD", "Worker_" .. look)
				site:SetAttribute("Frame", origin)
				for _, name in ipairs({ "Spine", "Head", "LeftArm", "LeftForeArm", "RightArm", "RightForeArm" }) do
					local bone = Instance.new("Bone")
					bone.Name, bone.WorldCFrame, bone.Parent = name, origin * CFrame.Angles(0.3, 0.2, 0), site
					table.insert(bones, { bone, look })
				end
				site.Parent = holder
			end
			for _ = 1, 40 do
				render:__fire(0.1)
			end
			local moved = {}
			for _, b in ipairs(bones) do
				local q = b[1].Transform
				if typeof(q) == "CFrame" then
					moved[b[2]] = (moved[b[2]] or 0) + 1
					if b[1].Name == "Head" and (origin.Rotation * CFrame.Angles(0.3, 0.2, 0) * q * CFrame.Angles(0.3, 0.2, 0):Inverse()).LookVector.X > -0.3 then
						bad("работник " .. b[2] .. " не смотрит на игрока")
					end
				end
			end
			for _, look in ipairs({ "Forge", "Tavern", "Stable", "Market", "Winery", "Chapel", "Mill", "Lighthouse" }) do
				if (moved[look] or 0) < 3 then
					bad("работник " .. look .. " не двигается")
				end
			end
			for _, name in ipairs({ "InHomeBase", "HomeRace", "HomeOrigin" }) do
				localPlayer:SetAttribute(name, nil)
			end
			bases:Destroy()
			Request.OnClientEvent:__fire({ inside = false, race = "Kingdom", myRace = "Kingdom", residents = {}, players = {} })
			fakeProfile.base = keep
			RS.ProfileRemotes.Snapshot.OnClientEvent:__fire({ profile = fakeProfile, status = "ok" })
			heartbeat:__fire(1)
			if shown(find("HomeQuestCard", "Step")) then
				bad("карточка задания осталась в лобби")
			end
		end
		if pg.Collection.DisplayOrder <= pg.BattleUI.DisplayOrder or pg.MatchReward.DisplayOrder <= pg.BattleUI.DisplayOrder then
			bad("карточка наград или коллекция лежат под лобби")
		end
		find("Collection", "Close").Activated:__fire()
		-- выбор умения бывает и в лобби: окна выбора лежат слоем выше кнопок боя
		if pg.SkillsModal.DisplayOrder <= pg.BattleUI.DisplayOrder then
			bad("выбор умения лежит под кнопками боя")
		end
		if pg.ClassPicker.DisplayOrder <= pg.BattleUI.DisplayOrder then
			bad("окно класса лежит под кнопками боя")
		end
		-- окно класса
		find("SkillsUI", "ClassButton").Activated:__fire()
		inside(find("ClassPicker", "ClassWindow"), "окно класса")
		inside(find("ClassPicker", "Close"), "закрытие окна класса")
		if compact then
			finger(find("ClassPicker", "Close"), "закрытие окна класса", 44)
		end
		find("ClassPicker", "Close").Activated:__fire()

		-- Первое состояние матча бывает неполным (без армии и башен): пустых тёмных окон быть не должно
		localPlayer:SetAttribute("MatchSide", 1)
		State:__fire({ phase = "battle", turn = 1, maxTurns = 7, side = 1, timeLeft = 30 })
		emptyPanels("начало матча")
		-- Матч: плашка хода, армия, выбор бойца, умения, пушка, кнопка графики, выход, мини-карта и сила армий
		matchState()
		emptyPanels("матч")
		local choice = find("BattleUI", "ChoicePanel")
		inside(choice, "выбор бойца")
		-- большая карта уступает место карточкам решения и не открывается, пока они на экране (отчёт dot 297)
		do
			local mini = find("BattleMap", "MiniMap")
			local tap = nil
			for _, d in ipairs(mini:GetDescendants()) do
				tap = tap or d.ClassName == "TextButton" and d or nil
			end
			local function noChoice()
				State:__fire({ phase = "battle", turn = 2, maxTurns = 7, side = 1, timeLeft = 30, wave = 1, waves = 4,
					myHp = 900, myMaxHp = 1000, enemyHp = 800, enemyMaxHp = 1000, message = "",
					myTowers = { 1, 0.5, 0 }, enemyTowers = { 1, 1, 0.2 }, army = { level = 3, power = 1.1, treasury = 40, nextPrice = 120 } })
			end
			noChoice()
			localPlayer:SetAttribute("SkillWindow", nil) -- окно способности проверяется отдельно
			tap.Activated:__fire()
			if not pg.BattleMapBig.Enabled then
				bad("большая карта не открылась")
			end
			game:GetService("RunService").Heartbeat:__fire(1 / 30)
			local bases = pg.BattleMapBig:FindFirstChild("Bases", true)
			if not string.find(bases.Text, "мы 90%%, враг 80%%") or not string.find(bases.Text, "через %d+ с") then
				bad("на большой карте нет прочности баз: " .. bases.Text)
			end
			inside(bases, "прочность баз")
			textFits(bases, "прочность баз")
			for _, attr in ipairs({ "ShopOpen", "SkillWindow" }) do -- лавку и окно способности карта не накрывает (dot 388)
				local had = localPlayer:GetAttribute(attr)
				localPlayer:SetAttribute(attr, true)
				if pg.BattleMapBig.Enabled then
					bad("большая карта осталась поверх окна: " .. attr)
				end
				tap.Activated:__fire()
				if pg.BattleMapBig.Enabled then
					bad("большая карта открылась поверх окна: " .. attr)
				end
				localPlayer:SetAttribute(attr, had)
			end
			tap.Activated:__fire()
			matchState()
			if pg.BattleMapBig.Enabled then
				bad("большая карта закрывает выбор армии")
			end
			tap.Activated:__fire()
			if pg.BattleMapBig.Enabled then
				bad("большая карта открылась поверх выбора армии")
			end
		end
		-- что выберется само, если не успеть: на телефоне в строке срока, на компьютере в подвале (отчёт dot 285)
		do
			game:GetService("RunService").Heartbeat:__fire(1 / 30)
			local clock, foot, title = choice:FindFirstChild("Clock"), choice:FindFirstChild("Foot"), choice:FindFirstChild("Title")
			if not string.find((shown(foot) and foot.Text or "") .. clock.Text, shown(foot) and "слабое место" or "левую", 1, true) then
				bad("выбор армии: не сказано, что возьмётся само: «" .. clock.Text .. "»")
			end
			for _, t in ipairs({ clock, title }) do
				if require("UiFit").textLines(t.Text, t.Size.X.Offset, t.TextSize) > 1 then
					bad("выбор армии: не в одну строку «" .. t.Text .. "»")
				end
			end
			-- урон по врагам уже развит дважды: сама возьмётся осада, средняя карточка
			State:__fire({ phase = "battle", turn = 2, maxTurns = 7, side = 1, timeLeft = 30, wave = 1, waves = 4,
				myHp = 900, myMaxHp = 1000, enemyHp = 800, enemyMaxHp = 1000, message = "",
				myTowers = { 1, 0.5, 0 }, enemyTowers = { 1, 1, 0.2 }, army = { level = 3, pickLine = "11", power = 1.1, treasury = 80, nextPrice = 67,
					choice = { level = 4, timeLeft = 15, options = {} } } })
			game:GetService("RunService").Heartbeat:__fire(1 / 30)
			if not shown(foot) and not string.find(clock.Text, "среднюю", 1, true) then
				bad("выбор армии: сама возьмётся средняя карточка, а сказано «" .. clock.Text .. "»")
			end
			local open = shown(title)
			workspace:SetAttribute("MatchOver", true)
			if not open or shown(title) then
				bad("карточки усиления закрывают празднование")
			end
			workspace:SetAttribute("MatchOver", nil)
			for _, t in ipairs({ clock, title }) do
				if require("UiFit").textLines(t.Text, t.Size.X.Offset, t.TextSize) > 1 then
					bad("выбор армии: не в одну строку «" .. t.Text .. "»")
				end
			end
			matchState()
		end
		-- живые сценки: без моделей на карточке крупная иконка, с моделями — бойцы, и тексты их не закрывают
		do
			local function sky(i)
				return choice:FindFirstChild("Option" .. i):FindFirstChild("Sky")
			end
			if not shown(sky(1):FindFirstChild("SceneIcon")) then
				bad("без моделей на карточке пусто")
			end
			local cards = Instance.new("Folder")
			cards.Name = "CardModels"
			for side = 1, 2 do
				for class in pairs(require("Config").Classes) do
					local model = Instance.new("Model")
					model.Name = side .. "_" .. class
					local root = Instance.new("Part")
					root.Name, root.Size, root.CFrame, root.Parent = "Root", Vector3.new(2, 5, 2), CFrame.new(), model
					model.PrimaryPart = root
					model:SetAttribute("Kind", "Kingdom_" .. class)
					model:SetAttribute("Pieces", 1)
					model.Parent = cards
				end
			end
			cards:SetAttribute("Models", 8)
			cards.Parent = RS
			matchState()
			for i = 1, 3 do
				local stage = sky(i):FindFirstChild("Stage")
				local world = stage:FindFirstChild("WorldModel")
				local root = nil
				for _, d in ipairs(world:GetDescendants()) do
					root = root or d.Name == "Root" and d or nil
				end
				if not root or shown(sky(i):FindFirstChild("SceneIcon")) then
					bad("сценка " .. i .. " не собралась")
				else
					local render, moved, was = game:GetService("RunService").RenderStepped, false, nil
					local cam = stage.CurrentCamera
					for _ = 1, 20 do
						render:__fire(0.1)
						moved = moved or was ~= nil and (cam.CFrame.Position - was).Magnitude > 0
						was = cam.CFrame.Position
						local till = os.clock() + 0.004
						while os.clock() < till do end
					end
					if not was then
						bad("сценка " .. i .. " стоит")
					end
				end
				for _, name in ipairs({ "UnitIcon", "UnitName", "Role", "Scale", "Points", "Facts" }) do
					local o, s = choice:FindFirstChild("Option" .. i):FindFirstChild(name), sky(i)
					local top, low = o.Position.Y.Offset, o.Position.Y.Offset + o.Size.Y.Offset
					if low > s.Position.Y.Offset and top < s.Position.Y.Offset + s.Size.Y.Offset then
						bad(name .. " закрывает сценку " .. i)
					end
				end
			end
			-- набор ещё не доехал: у бойца нет основной детали или не хватает частей. Окно открыто, вместо сценки иконка
			local function rebuilt(what, spoil)
				localPlayer:SetAttribute("MatchSide", 1)
				State:__fire({ phase = "ended" })
				spoil()
				matchState()
				if not shown(choice) or not shown(sky(1):FindFirstChild("SceneIcon")) then
					bad(what .. ": нет окна выбора или иконки")
				end
				for _, d in ipairs(sky(1):FindFirstChild("Stage"):GetDescendants()) do
					if d.Name == "Root" then
						bad(what .. ": недособранный боец остался")
					end
				end
			end
			rebuilt("не все части", function()
				for _, model in ipairs(cards:GetChildren()) do
					model:SetAttribute("Pieces", 5)
				end
			end)
			rebuilt("число частей не доехало", function()
				for _, model in ipairs(cards:GetChildren()) do
					model:SetAttribute("Pieces", nil)
				end
			end)
			rebuilt("нет основной детали", function()
				for _, model in ipairs(cards:GetChildren()) do
					model:SetAttribute("Pieces", 1)
					model.PrimaryPart = nil
				end
			end)
			cards:Destroy()
			-- у выбора армии идёт срок: окно умений ждёт, пока решение не принято
			local skillPick = find("SkillsModal", "Upgrade") -- первая способность: окно открывается само
			local keepCards = localPlayer:GetAttribute("Cards")
			local slots = {}
			for _, slot in ipairs({ "Skill_Q", "Skill_W", "Skill_E" }) do
				slots[slot] = localPlayer:GetAttribute(slot)
				localPlayer:SetAttribute(slot, nil)
			end
			if shown(skillPick) then
				bad("окно умений закрывает выбор армии")
			end
			-- матч начат, а карта ещё строится: видно, чего ждём, окна способности и шара поверх лобби нет
			do
				local plate, orbFrame = find("BattleUI", "BuildWait"), find("SkillsUI", "Level")
				local hadQ, hadSide = localPlayer:GetAttribute("Skill_Q"), localPlayer:GetAttribute("MatchSide")
				lobbyState()
				localPlayer:SetAttribute("Skill_Q", nil)
				if shown(plate) then
					bad("надпись про стройку видна в лобби")
				end
				local realDelay, due = task.delay, {}
				task.delay = function(_, f)
					table.insert(due, f)
				end
				localPlayer:SetAttribute("ArenaWait", true)
				localPlayer:SetAttribute("MatchSide", 1)
				if shown(plate) then
					bad("надпись про стройку мелькает: появилась без паузы")
				end
				for _, f in ipairs(due) do
					f()
				end
				-- заставка снялась, а следом ArenaWait: надпись не успевает мелькнуть
				workspace:SetAttribute("MatchIntro", "short")
				due = {}
				workspace:SetAttribute("MatchIntro", nil)
				localPlayer:SetAttribute("ArenaWait", nil)
				for _, f in ipairs(due) do
					f()
				end
				if shown(plate) then
					bad("надпись про стройку осталась после заставки")
				end
				due = {}
				localPlayer:SetAttribute("ArenaWait", true)
				for _, f in ipairs(due) do
					f()
				end
				task.delay = realDelay
				if not shown(plate) then
					bad("карта строится, а надписи нет")
				end
				inside(plate, "надпись про стройку")
				textFits(plate:FindFirstChildOfClass("TextLabel"), "надпись про стройку")
				if shown(skillPick) or shown(orbFrame) then
					bad("карта строится, а окно способности или шар уровня уже на экране")
				end
				for _, name in ipairs({ "Header", "LobbyFriendsButton" }) do
					apart({ { plate, "надпись про стройку" }, { find("BattleUI", name), name } })
				end
				local quit = find("BattleUI", "WaitLeave")
				finger(quit, "«Выйти» во время стройки", 44)
				inside(quit, "«Выйти» во время стройки")
				apart({ { quit, "«Выйти» во время стройки" }, { plate:FindFirstChildOfClass("TextLabel"), "надпись про стройку" } })
				local hadIntro = workspace:GetAttribute("MatchIntro")
				workspace:SetAttribute("MatchIntro", "short")
				if shown(plate) or shown(skillPick) or shown(orbFrame) then
					bad("в заставке видны надпись про стройку, окно способности или шар")
				end
				workspace:SetAttribute("MatchIntro", hadIntro)
				localPlayer:SetAttribute("ArenaWait", nil)
				if shown(plate) or not shown(orbFrame) or not shown(skillPick) then
					bad("карта готова, а надпись осталась или окно способности не открылось")
				end
				-- матч сорвался: причина видна в комнате и стоит, пока идёт отсчёт
				localPlayer:SetAttribute("MatchSide", nil)
				State:__fire({ phase = "ended", trouble = true, message = "Не удалось построить мир. Перезайдите в игру." })
				battle.Lobby.OnClientEvent:__fire({ status = "idle", online = 1, room = { mode = "bot", started = true, backIn = 12 } })
				local why = nil
				for _, d in ipairs(find("BattleUI", "ModeSelect"):GetDescendants()) do
					if d.ClassName == "TextLabel" and shown(d) and string.find(d.Text, "Не удалось построить мир. Перезайдите в игру. Возврат в лобби через 12 с.", 1, true) then
						why = d
					end
				end
				if why then
					textFits(why, "причина срыва матча")
					inside(why, "причина срыва матча")
				else
					bad("матч сорвался, а почему, не видно")
				end
				lobbyState()
				localPlayer:SetAttribute("Skill_Q", hadQ)
				localPlayer:SetAttribute("MatchSide", hadSide)
			end
			-- очки трёх шкал, свои и врага, видны весь бой (просьба ilias)
			do
				State:__fire({ phase = "battle", turn = 4, side = 1, timeLeft = 30, wave = 2, waves = 4,
					myHp = 900, myMaxHp = 1000, enemyHp = 800, enemyMaxHp = 1000, message = "", enemyArmyLevel = 5, enemyPickLine = "3313",
					myTowers = { 1, 0.5, 0 }, enemyTowers = { 1, 1, 0.2 }, army = { level = 4, pickLine = "112", power = 1.1, treasury = 40, nextPrice = 120 } })
				local mine, enemy, row = find("BattleUI", "ScoreMine"), find("BattleUI", "ScoreEnemy"), find("BattleUI", "ScoreRow")
				local got = {}
				for i = 1, 3 do
					for k, box in ipairs({ mine, enemy }) do
						local value = compact and row:FindFirstChild((k == 1 and "Mine" or "Enemy") .. i) or box:FindFirstChild("Points" .. i)
						table.insert(got, shown(value) and value.Text or "?")
					end
				end
				-- впереди тот, у кого больше: его число цветное, и чем больше отрыв, тем ярче (просьба ilias)
				do
					local paint = require("ArmyScore").color
					local function vivid(c)
						return math.max(c.R, c.G, c.B) - math.min(c.R, c.G, c.B)
					end
					local small, big = paint(1, 3, 2), paint(1, 7, 1)
					if vivid(small) < 0.2 or vivid(big) <= vivid(small) + 0.1 or small.B < small.R or paint(2, 1, 7).R < paint(2, 1, 7).B
						or vivid(paint(2, 7, 1)) > 0.1 or paint(1, 2, 2) ~= paint(2, 2, 2) then
						bad("цвет очков армий не показывает, кто впереди")
					end
					local m = compact and row.Mine3 or mine.Points3
					if vivid(m.TextColor3) > 0.1 then
						bad("отстающий по прочности выделен цветом")
					end
				end
				if table.concat(got) ~= "211003" then
					bad("очки армий на экране: " .. table.concat(got) .. " вместо 211003")
				end
				for _, box in ipairs(compact and { row } or { mine, enemy }) do
					inside(box, "очки армий")
					for _, l in ipairs(box:GetChildren()) do
						if l.ClassName == "TextLabel" then
							textFits(l, "очки армий")
						end
					end
				end
			end
			-- берсерк отмечен весь ход: словом у номера хода, на телефоне в свёрнутой плашке красным временем
			do
				local header = find("BattleUI", "Header")
				local function berserk(on)
					State:__fire({ phase = "battle", turn = 10, side = 1, timeLeft = 30, wave = 2, waves = 4, berserk = on,
						myHp = 900, myMaxHp = 1000, enemyHp = 800, enemyMaxHp = 1000, message = "",
						myTowers = { 1, 0.5, 0 }, enemyTowers = { 1, 1, 0.2 }, army = { level = 3, power = 1.1, treasury = 40, nextPrice = 120 } })
					game:GetService("RunService").Heartbeat:__fire(1 / 30)
					local time = header:FindFirstChild("ChipTime")
					local number = find("BattleUI", compact and "ChipTurn" or "TurnCircle"):FindFirstChild("Number")
					if not shown(number) or number.Text ~= (compact and "Ход 10" or "10") then
						bad("в кружке не номер хода: «" .. number.Text .. "»")
					end
					local function red(o)
						return o.TextColor3.R > 0.95 and math.abs(o.TextColor3.G - 130 / 255) < 0.01
					end
					if shown(time) and red(time) ~= red(number) then
						bad("берсерк отмечен только у времени или только у хода")
					end
					return red(number)
				end
				if not berserk(true) then
					bad("берсерк не отмечен в плашке хода")
				end
				if berserk(nil) then
					bad("метка берсерка осталась без берсерка")
				end
			end
			-- 2 на 2: свой голос отдан, напарник ещё думает, окно армии открыто
			State:__fire({ phase = "battle", turn = 2, maxTurns = 7, side = 1, timeLeft = 30, wave = 1, waves = 4,
				myHp = 900, myMaxHp = 1000, enemyHp = 800, enemyMaxHp = 1000, message = "",
				myTowers = { 1, 0.5, 0 }, enemyTowers = { 1, 1, 0.2 }, army = { level = 3, power = 1.1, treasury = 40, nextPrice = 120,
					choice = { level = 3, timeLeft = 10, myVote = 1, options = { { name = "Копейщик" }, { name = "Лучник" } } } } })
			if not shown(choice) or shown(skillPick) then
				bad("после своего голоса окно умений закрывает выбор армии")
			end
			-- напарник ещё выбирает: вместо окна полоска; нажатие открывает окно, голос можно сменить
			local strip = find("BattleUI", "ChoiceWait")
			local function duo(myVote, mateVote, myGiven, mateGiven)
				State:__fire({ phase = "battle", turn = 2, maxTurns = 7, side = 1, timeLeft = 30, wave = 1, waves = 4,
					myHp = 900, myMaxHp = 1000, enemyHp = 800, enemyMaxHp = 1000, message = "", allies = { "Боря" },
					myTowers = { 1, 0.5, 0 }, enemyTowers = { 1, 1, 0.2 }, army = { level = 3, power = 1.1, treasury = 40, nextPrice = 120,
						choice = { level = 4, timeLeft = 10, myVote = myVote, myGiven = myGiven, mate = { vote = mateVote, given = mateGiven }, options = {} } } })
			end
			local function text(name, i)
				return (i and choice:FindFirstChild("Option" .. i) or strip):FindFirstChild(name).Text
			end
			State:__fire({ phase = "ended" }) -- голос прошлого матча забыт
			localPlayer:SetAttribute("MatchSide", 1)
			duo(nil, nil, 13, 20)
			if not shown(choice) or shown(strip) then
				bad("никто не выбрал: окно выбора должно быть открыто")
			end
			-- кто решит при споре, сказано до первого голоса; на телефоне и что возьмётся само, если промолчат оба
			game:GetService("RunService").Heartbeat:__fire(1 / 30)
			local clockText = choice:FindFirstChild("Clock")
			if not string.find(choice:FindFirstChild("Focus").Text, "Спор решит напарник", 1, true)
				or not shown(choice:FindFirstChild("Foot")) and not string.find(clockText.Text, " с берём ", 1, true) then
				bad("до первого голоса не сказано, кто решает: «" .. clockText.Text .. "»")
			end
			if require("UiFit").textLines(clockText.Text, clockText.Size.X.Offset, clockText.TextSize) > 1 then
				bad("не в одну строку «" .. clockText.Text .. "»")
			end
			duo(nil, 2, 13, 20)
			game:GetService("RunService").Heartbeat:__fire(1 / 30)
			if not shown(choice:FindFirstChild("Foot")) and not string.find(clockText.Text, "решит напарник", 1, true) then
				bad("напарник выбрал, а на телефоне не сказано, что решит он: «" .. clockText.Text .. "»")
			end
			if not shown(choice) or shown(strip) or text("Scale", 2) ~= "Выбор напарника"
				or not string.find(choice:FindFirstChild("Focus").Text, "Спор решит напарник: с прошлого уровня вы сдали 13, напарник 20", 1, true) then
				bad("выбор напарника не виден в окне")
			end
			for _, given in ipairs({ { 13, 20 }, { 120.5, 13 }, { 20, 20 } }) do
				duo(3, nil, given[1], given[2])
				if shown(choice) or not shown(strip) or shown(skillPick) then
					bad("после своего голоса окно не свернулось в полоску")
				end
				inside(strip, "полоска ожидания напарника")
				finger(strip, "полоска ожидания напарника", 44)
				for _, name in ipairs({ "WaitTop", "WaitLow", "WaitChange" }) do
					local o = strip:FindFirstChild(name)
					if utf8.len(o.Text) * o.TextSize * 0.6 > o.Size.X.Offset + 1 then
						bad(string.format("не влезает «%s» в %d", o.Text, o.Size.X.Offset))
					end
				end
				local rows = { { strip, "полоска ожидания" }, { find("BattleUI", "Header"), "верхняя плашка" }, { find("BattleUI", "TurnCircle"), "кружок хода" }, { find("BattleUI", "ScoreMine"), "очки своей армии" }, { find("BattleUI", "ScoreEnemy"), "очки армии врага" }, { find("BattleUI", "ScoreRow"), "очки армий" }, { find("BattleUI", "NewsLine"), "новость боя" }, { find("BattleMap", "Field"), "карта" },
					{ find("SkillsUI", "Slot_Q"), "умение Q" }, { find("SkillsUI", "Slot_W"), "умение W" } }
				apart(rows)
			end
			strip.MouseButton1Click:__fire()
			if not shown(choice) or shown(strip) then
				bad("полоска ожидания не открыла окно выбора")
			end
			duo(3, nil, 13, 20)
			if not shown(choice) then
				bad("открытое снова окно свернулось само")
			end
			choice:FindFirstChild("Option1").MouseButton1Click:__fire()
			if shown(choice) or not shown(strip) then
				bad("новый голос не свернул окно")
			end
			State:__fire({ phase = "battle", turn = 2, maxTurns = 7, side = 1, timeLeft = 30, wave = 1, waves = 4,
				myHp = 900, myMaxHp = 1000, enemyHp = 800, enemyMaxHp = 1000, message = "",
				myTowers = { 1, 0.5, 0 }, enemyTowers = { 1, 1, 0.2 }, army = { level = 3, power = 1.1, treasury = 40, nextPrice = 120 } })
			if not shown(skillPick) then
				bad("после выбора армии окно умений не появилось")
			end
			for slot, v in pairs(slots) do
				localPlayer:SetAttribute(slot, v)
			end
			localPlayer:SetAttribute("Cards", keepCards)
			matchState()
			if shown(skillPick) then
				bad("способность выбрана, а окно прокачки осталось")
			end
		end
		for i = 1, 2 do
			finger(choice:FindFirstChild("Option" .. i), "карточка бойца", 44)
		end
		if shown(choice:FindFirstChild("Close")) then
			bad("выбор бойца можно закрыть крестиком")
		end
		-- то же окно заранее: кнопка «Что даст N уровень» открывает просмотр, крестик закрывает
		do
			State:__fire({ phase = "battle", turn = 2, maxTurns = 7, side = 1, timeLeft = 30, wave = 1, waves = 4,
				myHp = 900, myMaxHp = 1000, enemyHp = 800, enemyMaxHp = 1000, message = "",
				myTowers = { 1, 0.5, 0 }, enemyTowers = { 1, 1, 0.2 }, enemyArmyLevel = 2, enemyPickLine = "2",
				army = { level = 3, power = 1.1, treasury = 40, nextPrice = 56 } })
			if shown(choice) then
				bad("без выбора окно прокачки открыто само")
			end
			local tap = nil
			for _, d in ipairs(find("BattleUI", "Header"):GetChildren()) do
				if d.ClassName == "TextButton" and d.Text == "" then
					tap = d
				end
			end
			if compact then
				tap.Activated:__fire()
			end
			local open = find("BattleUI", compact and "ArmyNext" or "ArmyTap")
			if not shown(open) then
				bad("нет кнопки «Что даст N уровень»")
			end
			inside(open, "«Что даст N уровень»")
			if touch then
				finger(open, "«Что даст N уровень»", 44)
			end
			if compact then
				apart({ { open, "«Что даст N уровень»" }, { find("BattleUI", "Graphics"), "«Графика»" }, { find("BattleUI", "Leave"), "«Выйти из матча»" } })
			end
			open.MouseButton1Click:__fire()
			if not shown(choice) then
				bad("просмотр следующего уровня не открылся")
			end
			inside(choice, "просмотр следующего уровня")
			finger(choice:FindFirstChild("Close"), "крестик окна прокачки", 36)
			choice:FindFirstChild("Close").MouseButton1Click:__fire()
			if shown(choice) then
				bad("крестик не закрыл просмотр")
			end
			matchState()
		end
		-- Рог последнего рубежа: круглая иконка только у стороны, которой он открыт; трубит с одного нажатия; откат
		local hornButton = find("HornUI", "Horn")
		do
			local rs = game:GetService("RunService")
			local hornEvent, sent = battle.Horn, 0
			local keepFire = rawget(hornEvent, "FireServer")
			rawset(hornEvent, "FireServer", function()
				sent += 1
			end)
			localPlayer:SetAttribute("HornOpen", nil)
			rs.RenderStepped:__fire(1 / 30)
			hornButton.Activated:__fire()
			if shown(hornButton) or sent > 0 then
				bad("Рог закрыт, а иконка видна или нажимается")
			end
			localPlayer:SetAttribute("HornOpen", true)
			rs.RenderStepped:__fire(1 / 30)
			local dial = hornButton:FindFirstChild("Cooldown")
			if not shown(hornButton) or shown(dial) then
				bad("Рог открыт, а иконки нет или на ней откат")
			end
			inside(hornButton, "иконка Рога")
			finger(hornButton, "иконка Рога", 48)
			hornButton.Activated:__fire()
			if sent ~= 1 then
				bad("нажатие на Рог не протрубило сразу")
			end
			localPlayer:SetAttribute("CD_Horn", workspace:GetServerTimeNow() + 125)
			rs.RenderStepped:__fire(1 / 30)
			hornButton.Activated:__fire()
			if sent ~= 1 or not shown(dial) or not string.match(dial.Seconds.Text, "^2:0%d$") then
				bad("Рог на откате: нажимается или нет цифр («" .. dial.Seconds.Text .. "»)")
			end
			-- затемнение снимается по часовой стрелке: сначала правая половина, потом левая
			local function edge(half)
				return dial[half].Disc:FindFirstChildOfClass("UIGradient").Rotation
			end
			localPlayer:SetAttribute("CD_Horn", workspace:GetServerTimeNow() + 225) -- прошла четверть из 300 с
			rs.RenderStepped:__fire(1 / 30)
			if math.abs(edge("Right") - 270) > 1 or edge("Left") ~= 0 then
				bad("затемнение Рога через четверть отката не там")
			end
			localPlayer:SetAttribute("CD_Horn", workspace:GetServerTimeNow() + 75)
			rs.RenderStepped:__fire(1 / 30)
			if edge("Right") ~= 360 or math.abs(edge("Left") - 90) > 1 then
				bad("затемнение Рога к концу отката не снято")
			end
			localPlayer:SetAttribute("CD_Horn", nil)
			rs.RenderStepped:__fire(1 / 30)
			rawset(hornEvent, "FireServer", keepFire)
		end
		do -- описания (просьба ilias): наведение на компьютере, касание на телефоне, у способностей и Рога — удержание
			local rs, UIS = game:GetService("RunService"), game:GetService("UserInputService")
			local hornWas = localPlayer:GetAttribute("HornOpen")
			localPlayer:SetAttribute("HornOpen", true)
			rs.RenderStepped:__fire(1 / 30)
			local list = { { hornButton, "Рог", true }, { find("ShopRow", "RelicHint"), "реликвии" } }
			for _, n in ipairs({ "Slot_Q", "Slot_W", "Slot_R", "Slot_E" }) do
				table.insert(list, { find("SkillsUI", n), n, true })
			end
			if compact then
				table.insert(list, { find("ShopRow", "GoldHint"), "золото" })
			elseif not touch then
				table.insert(list, { find("BattleUI", "ArmyPanel"), "панель армии" })
				table.insert(list, { find("SkillsUI", "Level"), "круг уровня" })
			end
			for _, d in ipairs(pg.BattleUI:GetDescendants()) do
				if string.match(d.Name, "^Cell%d$") and shown(d) then
					table.insert(list, { d, "очки " .. d.Parent.Name .. d.Name })
				end
			end
			local later = task.delay
			for _, t in ipairs(list) do
				if shown(t[1]) then
					local finger_ = { UserInputType = Enum.UserInputType.Touch, Position = Vector2.new(5, 5) }
					if touch then
						task.delay = function(_, f)
							f()
						end
						t[1].InputBegan:__fire(finger_)
						task.delay = later
						UIS.InputEnded:__fire(finger_)
						if t[3] then
							local fired = 0
							local event = game:GetService("ReplicatedStorage").BattleRemotes.Horn
							local keep = rawget(event, "FireServer")
							rawset(event, "FireServer", function()
								fired += 1
							end)
							t[1].Activated:__fire(finger_)
							rawset(event, "FireServer", keep)
							if fired > 0 then
								bad(t[2] .. ": удержание показало описание и ещё сработало")
							end
						end
					else
						t[1].MouseEnter:__fire()
					end
					local tip = find("HintTip", "Tip")
					if not tip or not shown(tip) or tip.Title.Text == "" or tip.Body.Text == "" then
						bad("нет описания: " .. t[2])
					else
						inside(tip, "описание: " .. t[2])
						if not touch then
							apart({ { tip, "описание" }, t })
							t[1].MouseLeave:__fire()
							if shown(tip) then
								bad("описание осталось без мыши: " .. t[2])
							end
						end
					end
					require("HintTip").hide()
				end
			end
			localPlayer:SetAttribute("HornOpen", hornWas)
		end
		-- все иконки способностей круглые
		for _, b in ipairs({ hornButton, find("SkillsUI", "Slot_Q"), find("SkillsUI", "Slot_W"), find("SkillsUI", "Slot_R"), find("SkillsUI", "Slot_E") }) do
			local c = b:FindFirstChildOfClass("UICorner")
			if not c or c.CornerRadius.Scale < 0.5 or b.Size.X.Offset ~= b.Size.Y.Offset then
				bad("иконка способности не круглая: " .. b.Name)
			end
		end
		local leave = find("BattleUI", "Leave")
		-- первое нажатие спрашивает: вопрос в одну строку не шире кнопки (снимок из Studio: вылезал за края)
		local function leaveFits(b)
			local before = b.Text
			b.MouseButton1Click:__fire()
			if b.Text == before then
				bad("«Выйти из матча» не переспрашивает")
			end
			for _, line in ipairs({ before, b.Text }) do
				if utf8.len(line) * b.TextSize * 0.62 > b.Size.X.Offset - 8 then
					bad("«Выйти из матча»: надпись шире кнопки «" .. line .. "»")
				end
			end
			b.MouseButton1Click:__fire()
			if b.Text ~= before then
				bad("после выхода на кнопке остался вопрос")
			end
		end
		if not compact then
			leaveFits(leave)
		end
		local hud = {
			{ find("BattleUI", "Header"), "плашка хода" }, { find("BattleUI", "TurnCircle"), "кружок хода" }, { find("BattleUI", "ScoreMine"), "очки своей армии" }, { find("BattleUI", "ScoreEnemy"), "очки армии врага" }, { find("BattleUI", "ScoreRow"), "очки армий" }, { find("BattleUI", "NewsLine"), "новость боя" }, { find("BattleUI", "ArmyPanel"), "панель армии" },
			{ find("SkillsUI", "Skills"), "умения" }, { find("SkillsUI", "Level"), "шар уровня" },
			{ find("SkillsUI", "Mana"), "полоса маны" },
			{ find("SkillsUI", "Health"), "полоса здоровья" },
			{ find("LiteModeGui", "Toggle"), "кнопка графики" }, { find("LaneDefenseUI", "Stand"), "«Встать»" },
			{ hornButton, "иконка Рога" },
			{ find("LaneDefenseUI", "CannonLabel"), "надпись пушки" }, { leave, "«Выйти из матча»" },
		}
		if not touch then -- подпись под картинкой способности влезает у каждого класса (Studio: у Лиходея обрезалась)
			local keep = {}
			for n, v in pairs({ HeroClass = "mage", HeroLevel = 5, Skill_Q = "A", Skill_W = "A" }) do
				keep[n] = localPlayer:GetAttribute(n) or false
				localPlayer:SetAttribute(n, v)
			end
			for _, id in ipairs(require("Config").HeroClasses.order) do
				localPlayer:SetAttribute("HeroClass", id)
				for _, slot in ipairs({ "Q", "W" }) do
					for _, t in ipairs(find("SkillsUI", "Slot_" .. slot):GetDescendants()) do
						if t.ClassName == "TextLabel" and shown(t) and string.find(t.Text, "способность") then
							bad("под иконкой " .. slot .. " лишняя подпись: " .. id)
						end
					end
				end
			end
			for n, v in pairs(keep) do
				localPlayer:SetAttribute(n, v or nil)
			end
		end
		if not touch then -- на компьютере рамка умений шире самих иконок: меряем иконки
			for i, p in ipairs(hud) do
				if p[2] == "умения" then
					p[1] = find("SkillsUI", "Slot_E")
				end
			end
		end
		for _, p in ipairs(hud) do
			inside(p[1], p[2])
		end
		local mapParts = { { find("BattleMap", "MiniMap"), "мини-карта" } }
		-- магазин и число реликвий под мини-картой (ilias), в панели армии реликвии не повторяются
		do
			local b, chip = find("ShopRow", "OpenShop"), find("ShopRow", "RelicPurse")
			inside(b, "кнопка магазина")
			inside(chip, "число реликвий")
			finger(b, "кнопка магазина", 44)
			if shown(b.ShopWord) then
				textFits(b.ShopWord, "кнопка магазина")
			end
			local _, my, _, mh = rect(mapParts[1][1])
			local _, by = rect(b)
			if (by < my + mh or by > my + mh + 13) and sz[1] >= 600 then -- на самом узком телефоне она справа от карты
				bad("кнопка магазина не под мини-картой")
			end
			-- слоты вещей гоблина: столько, сколько герой носит; купленная вещь встаёт в первый
			local most = require("Config").Goblin.maxItems
			for i = 1, most do
				local slot = find("ShopRow", "Slot" .. i)
				if shown(slot) == compact then
					bad("слот вещи " .. i .. ": нужен на компьютере и планшете, на телефоне нет")
				elseif not compact then
					inside(slot, "слот вещи " .. i)
					table.insert(hud, { slot, "слот вещи " .. i })
				end
			end
			if pg.ShopRow:FindFirstChild("Slot" .. most + 1) then
				bad("слотов больше, чем вещей на герое")
			end
			local item = nil
			for _, it in ipairs(require("Config").Goblin.items) do
				item = item or not it.stack and it or nil
			end
			local had = localPlayer:GetAttribute("Item_" .. item.id)
			localPlayer:SetAttribute("Item_" .. item.id, true)
			if not find("ShopRow", "Slot1"):FindFirstChild("ItemPicture").Visible then
				bad("купленная вещь не видна в слоте")
			end
			localPlayer:SetAttribute("Item_" .. item.id, had)
			if pg.BattleUI:FindFirstChild("RelicsValue", true) then
				bad("реликвии показаны дважды")
			end
			-- сообщение боя и «+N в казну» (dot 385): ни на магазин, ни на очки, здоровье, шар уровня и панель армии
			do
				local top = UiFitRules.phoneTop(pg.BattleUI)
				local function ghost(x, y, w, h)
					local f = Instance.new("Frame")
					f.Position, f.Size, f.Parent = UDim2.fromOffset(x, y), UDim2.fromOffset(w, h), zoneGui
					return f
				end
				if compact then
					local f, had = ghost(top.header.x, top.header.y, top.notice.w, top.header.h), localPlayer:GetAttribute("BattleNotice")
					localPlayer:SetAttribute("BattleNotice", true)
					if pg.ShopRow.Enabled ~= false then
						apart({ { f, "сообщение боя" }, { b, "кнопка магазина" }, { chip, "число реликвий" } })
					end
					localPlayer:SetAttribute("BattleNotice", nil)
					if pg.ShopRow.Enabled == false then
						bad("магазин не вернулся после сообщения боя")
					end
					localPlayer:SetAttribute("BattleNotice", had)
					f:Destroy()
				end
				local x, y, w = UiFitRules.depositPlace(pg.BattleUI, compact and math.min(166, (select(3, rect(find("BattleUI", "Header"))))) or 0)
				if x then
					local f = ghost(x, y - 15, w, 30)
					inside(f, "«+N в казну»")
					for _, p in ipairs({ { b, "кнопка магазина" }, { chip, "число реликвий" }, mapParts[1], { find("BattleUI", "ArmyPanel"), "панель армии" }, { find("BattleUI", "ScoreRow"), "очки армий" },
						{ find("SkillsUI", "Level"), "шар уровня" }, { find("SkillsUI", "Health"), "полоса здоровья" }, { find("SkillsUI", "Slot_Q"), "умение Q" } }) do
						apart({ { f, "«+N в казну»" }, p })
					end
					f:Destroy()
				elseif sz[1] >= 600 then
					bad("«+N в казну» негде показать")
				end
			end
			-- вышел из матча, пока золото уходит в казну: надпись и монеты не остаются в лобби (dot 434)
			do
				local counter = pg:FindFirstChild("DepositCounter", true)
				local had = { MatchSide = localPlayer:GetAttribute("MatchSide"), Pocket = localPlayer:GetAttribute("Pocket"), Depositing = localPlayer:GetAttribute("Depositing") }
				local function sell(side)
					localPlayer:SetAttribute("MatchSide", side)
					localPlayer:SetAttribute("Pocket", 50)
					localPlayer:SetAttribute("Depositing", "near")
					localPlayer:SetAttribute("Pocket", 30)
				end
				if not counter then
					bad("нет надписи «+N в казну»")
				else
					sell(1)
					local free = UiFitRules.depositPlace(pg.BattleUI, compact and pg.BattleUI.Header.AbsoluteSize.X or 0)
					-- на телефоне под раскрытым сообщением круга армии и надписи нет
					if free and (not compact or pg.BattleUI.ArmyOrb.Visible) and not counter.Visible then
						bad("золото уходит в казну, а «+N в казну» нет")
					end
					localPlayer:SetAttribute("MatchSide", nil)
					localPlayer:SetAttribute("Pocket", 0) -- карман обнуляет сервер, это не сдача
					if counter.Visible then
						bad("«+N в казну» осталась после выхода из матча")
					end
				end
				for _, k in ipairs({ "Depositing", "Pocket", "MatchSide" }) do
					localPlayer:SetAttribute(k, had[k])
				end
			end
			-- Рог и зелье справа от способностей; зелье видно, только когда оно есть
			localPlayer:SetAttribute("Potions", nil)
			local potion = find("HornUI", "Potion")
			if shown(potion) then
				bad("зелья нет, а иконка видна")
			end
			localPlayer:SetAttribute("Potions", 2)
			if shown(potion) == touch then
				bad("иконка зелья: только на компьютере, на телефоне своя кнопка")
			end
			if not touch then
				inside(potion, "иконка зелья")
				table.insert(hud, { potion, "иконка зелья" })
			end
			table.insert(hud, { b, "кнопка магазина" })
			table.insert(hud, { chip, "число реликвий" })
			-- вдали от гоблина: список открыт, но покупать нельзя
			local was = localPlayer:GetAttribute("Shards")
			localPlayer:SetAttribute("Shards", 50)
			if find("ShopRow", "RelicCount").Text ~= "50" then
				bad("число реликвий у кнопки магазина не обновилось")
			end
			local choosing = localPlayer:GetAttribute("ArmyChoosing")
			b.Activated:__fire()
			local shop = find("ShopUI", "Shop")
			if shown(shop) then
				local buy = find("ShopUI", "Row_potion"):FindFirstChild("Buy")
				if not string.find(buy.Text, "%d") and not string.find(buy.Text, "Полно") then
					bad("вдали от гоблина у зелья нет цены: " .. buy.Text)
				end
				b.Activated:__fire()
			else
				bad("кнопка магазина не открыла лавку")
			end
			localPlayer:SetAttribute("Shards", was)
			localPlayer:SetAttribute("ArmyChoosing", choosing)
		end
		if pg.BattleMap:FindFirstChild("Graph", true) then
			bad("график силы армий вернулся на экран") -- ilias попросил убрать
		end
		if pg.BattleMap:FindFirstChild("PowerStrip", true) then
			bad("полоса «сила бойцов» вернулась на экран") -- тоже
		end
		if not shown(find("BattleMap", "MiniMap"):FindFirstChildOfClass("TextButton")) then
			bad("касание мини-карты не открывает большую")
		end
		-- стрелок за пушкой видит другие линии: мини-карта на месте, открывает большую карту и ничего не закрывает
		if touch then
			local map = mapParts[1][1]
			if not shown(map) or not shown(map:FindFirstChildOfClass("TextButton")) then
				bad("за пушкой нет мини-карты или касание её не открывает")
			end
			inside(map, "мини-карта за пушкой")
			apart({ mapParts[1], { find("LaneDefenseUI", "Stand"), "«Встать»" }, { find("LaneDefenseUI", "CannonLabel"), "надпись пушки" }, { find("BattleUI", "Header"), "плашка хода" }, { find("BattleUI", "TurnCircle"), "кружок хода" }, { find("BattleUI", "ScoreMine"), "очки своей армии" }, { find("BattleUI", "ScoreEnemy"), "очки армии врага" }, { find("BattleUI", "ScoreRow"), "очки армий" }, { find("BattleUI", "NewsLine"), "новость боя" } })
		end
		-- компьютер и планшет: большой верхней плашки нет, только кружок хода и новость, которая сама пропадает (ilias)
		if not compact then
			local beat, os0, ahead = game:GetService("RunService").Heartbeat, os, 0
			os = setmetatable({ clock = function()
				return os0.clock() + ahead
			end }, { __index = os0 })
			ahead = 40
			local circle, line = find("BattleUI", "TurnCircle"), find("BattleUI", "NewsLine")
			local function send(phase, message)
				State:__fire({ phase = phase, turn = 12, side = 2, timeLeft = 9, wave = 1, waves = 4,
					myHp = 900, myMaxHp = 1000, enemyHp = 800, enemyMaxHp = 1000, message = message,
					myTowers = { 1, 0.5, 0 }, enemyTowers = { 1, 1, 0.2 }, army = { level = 3, power = 1.1, treasury = 40, nextPrice = 120 } })
				beat:__fire(0)
			end
			for _, text in ipairs({ "Низ: ваши ворота открыты! Защищайте Цитадель.", "Враг: Вольное Братство. Бейте зверей в лагерях, с золотом возвращайтесь на базу." }) do
				ahead += 20
				send("battle", text)
				if shown(find("BattleUI", "Header")) or not shown(circle) or circle:FindFirstChild("Number").Text ~= "12" then
					bad("вместо кружка хода снова плашка")
				end
				if not shown(line) or line.Text ~= text then
					bad("новость боя не видна под кружком")
				end
				inside(circle, "кружок хода")
				inside(line, "новость боя")
				textFits(line, "новость боя")
				apart({ { circle, "кружок хода" }, { find("BattleUI", "ScoreMine"), "очки своей армии" }, { find("BattleUI", "ScoreEnemy"), "очки армии врага" }, { line, "новость боя" }, { find("BattleMap", "MiniMap"), "мини-карта" } })
				ahead += 9
				beat:__fire(0)
				if shown(line) then
					bad("новость боя висит дольше срока")
				end
			end
			send("pause", "")
			if circle:FindFirstChild("Note").Text ~= "9 с" then
				bad("в передышку в кружке нет секунд до хода: «" .. circle:FindFirstChild("Note").Text .. "»")
			end
			os = os0
			matchState()
		end
		-- телефон: у карты маленькая плашка с иконками (просьба ilias: строка во весь экран закрывала бой),
		-- панель армии только в раскрытой плашке
		if compact then
			game:GetService("RunService").Heartbeat:__fire(1 / 30) -- строка хода обновляется каждый кадр
			local hx, hy, hw, hh = rect(find("BattleUI", "Header"))
			if shown(find("BattleUI", "ArmyPanel")) then
				bad("телефон: панель армии видна без раскрытия плашки")
			end
			if hy + hh > 36 or hw > 250 then
				bad(string.format("телефон: плашка боя велика (%d×%d до %d)", hw, hh, hy + hh))
			end
			-- плашка с числами перекрывала экран (ilias): у карты только кружок хода, казна полоской под картой, золото у магазина
			-- уровень армии золотым кругом под очками, рядом сколько золота в казне (ilias: плашек с надписями нет)
			local armyOrb, need = find("BattleUI", "ArmyOrb"), find("BattleUI", "ArmyNeed")
			local gunnerWas, beat = localPlayer:GetAttribute("Gunner"), game:GetService("RunService").Heartbeat
			if gunnerWas ~= nil then -- за пушкой на низком экране на месте круга стоит «Встать»
				local stand = find("LaneDefenseUI", "Stand")
				apart({ { stand, "«Встать»" }, { armyOrb, "уровень армии" }, { need, "казна у круга армии" } })
				localPlayer:SetAttribute("Gunner", nil)
				beat:__fire(1 / 30)
			end
			if not shown(armyOrb) or armyOrb.Number.Text == "" or not string.find(need.Text, "/", 1, true) then
				bad("телефон: нет круга уровня армии с казной")
			end
			inside(armyOrb, "уровень армии")
			finger(armyOrb, "уровень армии", 44)
			do -- покоящийся джойстик Roblox на телефоне: круг 88 с серединой в (66, низ − 56); он ложился на «Армия 0/21» (Studio, 552366b)
				for _, o in ipairs({ armyOrb, need, find("BattleUI", "ArmyWord"), find("BattleUI", "ScoreRow") }) do
					local x, y, _, h = rect(o)
					if shown(o) and x < 110 and y + h > H - 100 then
						bad(string.format("телефон: джойстик лежит на %s (%d,%d)", o.Name, x, y))
					end
				end
			end
			apart({ { armyOrb, "уровень армии" }, { need, "казна у круга армии" }, { find("SkillsUI", "Slot_Q"), "умение Q" }, { find("SkillsUI", "Slot_W"), "умение W" }, mapParts[1], { find("ShopRow", "OpenShop"), "кнопка магазина" }, { find("BattleUI", "ScoreRow"), "очки армий" } })
			localPlayer:SetAttribute("Gunner", gunnerWas)
			beat:__fire(1 / 30)
			if not string.find(find("BattleUI", "ChipTurn").Number.Text, "^Ход %d") then
				bad("телефон: у числа хода нет слова «Ход»")
			end
			if hw > 100 or find("BattleUI", "Header").BackgroundTransparency < 1 then
				bad("телефон: у карты снова плашка, а не один кружок хода (" .. hw .. ")")
			end
			if not shown(find("ShopRow", "GoldCount")) or find("ShopRow", "GoldCount").Text ~= tostring(localPlayer:GetAttribute("Pocket") or 0) then
				bad("телефон: у магазина нет золота в кармане")
			end
			for _, name in ipairs({ "ChipTime" }) do
				local cx, _, cw = rect(find("BattleUI", name))
				if shown(find("BattleUI", name)) and (cx < hx or cx + cw > hx + hw + 0.5) then
					bad("телефон: число " .. name .. " вышло за плашку")
				end
			end
			-- соперника заменил бот: метка в свёрнутой плашке, и без замены её нет
			for _, stand in ipairs({ true, false }) do
				State:__fire({ phase = "pause", turn = 12, side = 1, timeLeft = 30, enemyStandIn = stand or nil,
					myHp = 900, myMaxHp = 1000, enemyHp = 800, enemyMaxHp = 1000, message = "",
					myTowers = { 1, 0.5, 0 }, enemyTowers = { 1, 1, 0.2 }, army = { level = 8, power = 1.1, treasury = 140, nextPrice = 252 } })
				game:GetService("RunService").Heartbeat:__fire(1 / 30)
				local bot = find("BattleUI", "ChipBot")
				if shown(bot) ~= stand then
					bad("телефон: метка бота " .. (stand and "не видна" or "осталась без бота"))
				elseif stand then
					local bx, _, bw = rect(bot)
					local px, _, pw = rect(find("BattleUI", "Header"))
					if bx + bw > px + pw + 0.5 or pw > require("UiFit").phoneTop(bot:FindFirstAncestorOfClass("ScreenGui")).notice.w then
						bad("телефон: метка бота не поместилась")
					end
				end
			end
			-- здесь проверяется строка: способности уже выбраны, иначе их окно откроется само и новости будут ждать
			local picked = {}
			for _, slot in ipairs({ "Skill_Q", "Skill_W", "Skill_E" }) do
				picked[slot] = localPlayer:GetAttribute(slot)
				localPlayer:SetAttribute(slot, picked[slot] or "A")
			end
			find("SkillsModal", "Upgrade").Visible = false
			-- сообщение боя на телефоне не раскрывает плашку поверх кнопок боя, а идёт в тонкой строке
			State:__fire({ phase = "battle", turn = 2, maxTurns = 7, side = 1, timeLeft = 30, wave = 1, waves = 4, enemyStandIn = true,
				myHp = 900, myMaxHp = 1000, enemyHp = 800, enemyMaxHp = 1000, message = "Башню бьют на верхней линии!",
				myTowers = { 1, 0.5, 0 }, enemyTowers = { 1, 1, 0.2 }, army = { level = 3, power = 1.1, treasury = 40, nextPrice = 120 } })
			game:GetService("RunService").Heartbeat:__fire(1 / 30)
			local _, hy2, _, hh2 = rect(find("BattleUI", "Header"))
			if hy2 + hh2 > 36 then
				bad("телефон: сообщение боя раскрыло плашку на " .. (hy2 + hh2) .. " px вниз")
			end
			if not string.find(find("BattleUI", "Header"):FindFirstChildOfClass("TextLabel").Text, "Башню бьют") then
				bad("телефон: сообщение боя не видно в строке хода")
			end
			-- и метка бота при новости остаётся (отчёт dot 296)
			if not shown(find("BattleUI", "ChipBot")) then
				bad("телефон: новость закрыла метку бота")
			end
			apart({ { find("BattleUI", "ChipBot"), "метка бота" }, { find("BattleUI", "ChipTime"), "время хода" },
				{ find("BattleUI", "Header"):FindFirstChildOfClass("TextLabel"), "новость" } })
			-- самые длинные сообщения боя видны целиком и в строке, и в раскрытой плашке (снимок: обрыв на «(зажмите»)
			do
				local Races, Advice, Cfg = require("Races"), require("ArmyAdvice"), require("Config")
				local long = { "Внешние башни пали. Открылся Рог: он усилит все три линии.",
					"Внешние башни врага пали. У него открылся Рог последнего рубежа.", "Рог протрубил! У всех ворот защитники, башни две волны бьют сильнее.",
					"Враг протрубил в Рог: у всех его ворот защитники, башни сильнее.", "Герой пал, знамя упало: армия 10 с бьёт на 25% слабее." }
				for _, race in ipairs({ "Kingdom", "Midnight", "Temple", "Pirates" }) do
					table.insert(long, "Враг: " .. Races.get(race).name .. ". Бейте зверей в лагерях, с золотом возвращайтесь на базу.")
				end
				for lv, level in pairs(Cfg.Army.levels) do
					for _, opt in pairs(level.options or {}) do
						table.insert(long, string.format("Армия получила %d уровень: %s. %s: теперь 8.", lv, opt.name, Advice.SCALES[opt.scale].name))
						table.insert(long, string.format("Армия врага: %d уровень. %s: теперь 8.", lv, Advice.SCALES[opt.scale].name))
					end
				end
				-- больше трёх новых видов бойцов сразу бывает, только если армия перескочила несколько уровней
				table.insert(long, "У врага в бою тяжёлая конница, осадные орудия и тяжёлые стрелки!")
				local header = find("BattleUI", "Header")
				local line = header:FindFirstChildOfClass("TextLabel")
				local os0, ahead = os, 0
				os = setmetatable({ clock = function()
					return os0.clock() + ahead
				end }, { __index = os0 })
				-- две новости подряд: первая не пропадает, вторая идёт следом, повтор по номеру показан снова; время хода видно
				do
					local GATE, FOE = long[2], "Армия врага: 3 уровень. Прочность: теперь 2."
					local function send(news)
						State:__fire({ phase = "pause", turn = 2, maxTurns = 7, side = 1, timeLeft = 30, wave = 1, waves = 4,
							myHp = 900, myMaxHp = 1000, enemyHp = 800, enemyMaxHp = 1000, message = news[#news].text, news = news,
							myTowers = { 1, 0.5, 0 }, enemyTowers = { 1, 1, 0.2 }, army = { level = 3, power = 1.1, treasury = 40, nextPrice = 120 } })
						game:GetService("RunService").Heartbeat:__fire(0)
					end
					ahead += 20
					local first, second = { n = 1, text = GATE }, { n = 2, text = FOE }
					send({ first, second })
					if line.Text ~= GATE then
						bad("телефон: вторая новость вытеснила первую: «" .. line.Text .. "»")
					end
					local time = find("BattleUI", "ChipTime")
					if W >= 640 and not shown(time) then
						bad("телефон: новость закрыла время хода")
					end
					if shown(time) then
						apart({ { time, "время хода" }, { line, "новость" } })
					end
					ahead += require("NewsQueue").LONG + 0.1
					send({ first, second })
					if line.Text ~= FOE then
						bad("телефон: вторая новость не показана следом")
					end
					ahead += 20
					send({ first, second })
					if shown(line) then
						bad("телефон: новость висит дольше срока")
					end
					send({ first, second, { n = 3, text = FOE } })
					if not shown(line) or line.Text ~= FOE then
						bad("телефон: повтор той же новости не показан")
					end
				end
				-- окно решения по армии закрывает строку: новость ждёт, пока его закроют
				do
					local function send(news, choice)
						State:__fire({ phase = "battle", turn = 2, maxTurns = 7, side = 1, timeLeft = 30, wave = 1, waves = 4,
							myHp = 900, myMaxHp = 1000, enemyHp = 800, enemyMaxHp = 1000, message = news[#news].text, news = news,
							myTowers = { 1, 0.5, 0 }, enemyTowers = { 1, 1, 0.2 }, army = { level = 3, power = 1.1, treasury = 40, nextPrice = 120, choice = choice } })
						game:GetService("RunService").Heartbeat:__fire(0)
					end
					ahead += 20
					local first, second = { n = 11, text = long[2] }, { n = 12, text = "Армия врага: 3 уровень. Прочность: теперь 2." }
					send({ first, second })
					send({ first, second }, { level = 3, timeLeft = 15, options = { { name = "Копейщик" }, { name = "Лучник" } } })
					if not shown(find("BattleUI", "ChoicePanel")) then
						bad("телефон: окно решения не открылось")
					end
					ahead += 15
					send({ first, second })
					if not shown(line) or line.Text ~= first.text then
						bad("телефон: новость прошла под окном решения, игрок её не видел")
					end
					ahead += require("NewsQueue").LONG + 0.1
					send({ first, second })
					if not shown(line) or line.Text ~= second.text then
						bad("телефон: вторая новость пропала после окна решения")
					end
					-- и под лавкой гоблина часы новости стоят (отчёт dot 376)
					ahead += 20
					local third = { n = 13, text = long[3] }
					send({ first, second, third })
					ahead += 2
					send({ first, second, third })
					localPlayer:SetAttribute("ShopOpen", true)
					send({ first, second, third })
					ahead += 15
					send({ first, second, third })
					localPlayer:SetAttribute("ShopOpen", nil)
					send({ first, second, third })
					if not shown(line) or line.Text ~= third.text then
						bad("телефон: новость прошла под лавкой")
					end
					ahead += 3.5
					send({ first, second, third })
					if shown(line) then
						bad("телефон: новость после лавки висит дольше срока")
					end
					-- и под окном способности: в учебном бою «У нас в бою гиганты!» под ним сгорала (Studio, сборка 4c81760)
					local window = find("SkillsModal", "Upgrade")
					window.Visible = true
					local fourth = { n = 14, text = "У нас в бою гиганты!" }
					send({ third, fourth })
					ahead += 15
					send({ third, fourth })
					window.Visible = false
					send({ third, fourth })
					if not shown(line) or line.Text ~= fourth.text then
						bad("телефон: новость прошла под окном способности")
					end
					ahead += 5.5
					send({ third, fourth })
					if shown(line) then
						bad("телефон: новость после окна способности висит дольше срока")
					end
				end
				for _, text in ipairs(long) do
					ahead += 20
					local st = { phase = "battle", turn = 2, maxTurns = 7, side = 1, timeLeft = 30, wave = 1, waves = 4,
						myHp = 900, myMaxHp = 1000, enemyHp = 800, enemyMaxHp = 1000, message = text,
						myTowers = { 1, 0.5, 0 }, enemyTowers = { 1, 1, 0.2 }, army = { level = 3, power = 1.1, treasury = 40, nextPrice = 120 } }
					State:__fire(st)
					game:GetService("RunService").Heartbeat:__fire(1 / 30)
					if line.Text ~= text or line.TextSize < 11 then
						bad("телефон: сообщение боя не то или мельче 11 «" .. line.Text .. "»")
					end
					textFits(line, "сообщение боя в строке")
					for _, d in ipairs(header:GetChildren()) do
						if d.ClassName == "TextButton" and d.Text == "" then
							d.Activated:__fire()
							for _, l in ipairs(header:GetChildren()) do
								if l.ClassName == "TextLabel" and l ~= line and l.Text == text then
									textFits(l, "сообщение боя в раскрытой плашке")
								end
							end
							d.Activated:__fire()
						end
					end
				end
				os = os0
			end
			for _, slot in ipairs({ "Skill_Q", "Skill_W", "Skill_E" }) do
				localPlayer:SetAttribute(slot, picked[slot])
			end
			matchState()
		end
		if compact and shown(leave) then
			bad("«Выйти из матча» на телефоне видна без раскрытия плашки хода")
		end
		if touch then
			for _, b in ipairs(casButtons) do
				inside(b[1], b[2])
				table.insert(hud, b)
			end
			-- вместо всей панели умений — сами иконки Q и W
			for i = #hud, 1, -1 do
				if hud[i][2] == "умения" then
					table.remove(hud, i)
				end
			end
			table.insert(hud, { find("SkillsUI", "Slot_Q"), "умение Q" })
			table.insert(hud, { find("SkillsUI", "Slot_W"), "умение W" })
			-- ультимейт на сенсорном экране появляется с 6 уровня и ни на что не ложится
			local levelWas, classWas = localPlayer:GetAttribute("HeroLevel"), localPlayer:GetAttribute("HeroClass")
			local ult = find("SkillsUI", "Slot_R")
			local function formLabel(slot) -- название способности: единственная надпись кнопки без кружка-подложки
				for _, d in ipairs(find("SkillsUI", "Slot_" .. slot):GetChildren()) do
					if d:IsA("TextLabel") and d.BackgroundTransparency == 1 and d.TextWrapped then
						return d
					end
				end
			end
			localPlayer:SetAttribute("HeroClass", "mage")
			localPlayer:SetAttribute("HeroLevel", 5)
			if shown(ult) then
				bad("ультимейт виден до 6 уровня")
			end
			localPlayer:SetAttribute("HeroLevel", 6)
			if not shown(ult) then
				bad("на 6 уровне ультимейта не видно")
			end
			inside(ult, "ультимейт")
			finger(ult, "ультимейт", 48)
			-- кнопка стоит ровно на отведённом ей месте: наложения с соседями проверяет рамка HeroUlt в casButtons
			for _, b in ipairs(casButtons) do
				if b[2] == "ультимейт" then
					local ax, ay, aw = rect(ult)
					local bx, by, bw = rect(b[1])
					if math.abs(ax - bx) > 1 or math.abs(ay - by) > 1 or math.abs(aw - bw) > 1 then
						bad(string.format("ультимейт не на своём месте: %d,%d %d вместо %d,%d %d", ax, ay, aw, bx, by, bw))
					end
				end
			end
			apart(hud)
			-- «Арумагус»: пока маг в облике, на кнопках способности сгустка, потом снова его собственные
			local form = require("Config").HeroClasses.mage.R.B.form
			local own = {}
			for _, slot in ipairs({ "Q", "W", "R" }) do
				own[slot] = formLabel(slot).Text
			end
			localPlayer:SetAttribute("FormUntil", workspace:GetServerTimeNow() + 10)
			for slot in pairs(own) do
				if formLabel(slot).Text ~= form[slot].name then
					bad("в облике на кнопке " .. slot .. " написано «" .. formLabel(slot).Text .. "»")
				end
			end
			localPlayer:SetAttribute("FormUntil", nil)
			for slot, was in pairs(own) do
				if formLabel(slot).Text ~= was then
					bad("после облика кнопка " .. slot .. " не вернулась")
				end
			end
			localPlayer:SetAttribute("HeroClass", classWas)
			localPlayer:SetAttribute("HeroLevel", levelWas)
			if compact then
				finger(find("LaneDefenseUI", "Stand"), "«Встать»", 48)
			end
			finger(find("SkillsUI", "Slot_Q"), "кнопка умения", 48)
			-- способности стоят колесом вокруг «Удара»: на одном расстоянии от его середины, и дуга здоровья на нём
			local function middle(o)
				local x, y, w, h = rect(o)
				return Vector2.new(x + w / 2, y + h / 2)
			end
			local qx = rect(find("SkillsUI", "Slot_Q"))
			local hub = middle(casButtons[1][1])
			local far = (middle(find("SkillsUI", "Slot_Q")) - hub).Magnitude
			for _, n in ipairs({ "Slot_W", "Level" }) do
				if math.abs((middle(find("SkillsUI", n)) - hub).Magnitude - far) > 2 then
					bad(n .. " не на круге вокруг «Удара»")
				end
			end
			if (middle(find("SkillsUI", "Health")) - hub).Magnitude > 1 then
				bad("дуга здоровья не вокруг «Удара»")
			end
			-- герой посередине экрана открыт: умения правее середины
			if qx < sz[1] / 2 + 20 then
				bad(string.format("умения близко к середине экрана, где герой (x %d)", qx))
			end
			if shown(find("SkillsUI", "Slot_E")) then
				bad("пассивное умение осталось в ряду с Q и W")
			end
			localPlayer:SetAttribute("Gunner", nil)
			local minimap = mapParts[1][1]
			local hud2 = { mapParts[1] }
			for _, p in ipairs(hud) do
				if p[2] ~= "«Встать»" and p[2] ~= "надпись пушки" then
					table.insert(hud2, p)
				end
			end
			inside(minimap, "мини-карта")
			apart(hud2)
			-- телефон: карта, на которую смотрят, выше зоны джойстика (левые 40% ширины ниже трети высоты)
			if compact then
				local x, y, w, h = rect(minimap)
				local ox = math.max(0, math.min(x + w, sz[1] * 0.4) - x)
				local oy = math.max(0, y + h - math.max(y, sz[2] / 3))
				if ox * oy > 0.25 * w * h then
					bad("мини-карта в зоне джойстика")
				end
			end
			-- телефон: касание по плашке хода раскрывает её вместе с «Выйти из матча»
			if compact then
				local header = find("BattleUI", "Header")
				local tap = nil
				for _, d in ipairs(header:GetChildren()) do
					if d.ClassName == "TextButton" and d ~= leave and d.Text == "" then
						tap = d
					end
				end
				tap.Activated:__fire()
				if not shown(leave) then
					bad("«Выйти из матча» не видна в раскрытой плашке хода")
				end
				leaveFits(leave)
				inside(leave, "«Выйти из матча»")
				finger(leave, "«Выйти из матча»", 34)
				finger(find("BattleUI", "Graphics"), "«Графика»", 44)
				-- раскрытая плашка не ложится на кнопки боя и Q/W справа, а панели армии на телефоне нет
				local opened = { { header, "раскрытая плашка хода" } }
				for _, b in ipairs(casButtons) do
					table.insert(opened, b)
				end
				table.insert(opened, { find("SkillsUI", "Slot_Q"), "умение Q" })
				table.insert(opened, { find("SkillsUI", "Slot_W"), "умение W" })
				apart(opened)
				inside(header, "раскрытая плашка хода")
				if shown(find("BattleUI", "ArmyPanel")) then
					bad("телефон: панель армии поверх раскрытой плашки")
				end
				tap.Activated:__fire()
			end
			localPlayer:SetAttribute("Gunner", 2)
		else
			localPlayer:SetAttribute("Gunner", nil)
			for _, p in ipairs(mapParts) do
				inside(p[1], p[2])
				table.insert(hud, p)
			end
			apart(hud)
			localPlayer:SetAttribute("Gunner", 2)
		end
		-- Учебный матч на сенсорном экране: карточка обучения и пустые тёмные окна в первые кадры
		if touch then
			lobbyState()
			localPlayer:SetAttribute("TutorialDone", false)
			localPlayer:SetAttribute("MatchSide", 1)
			State:__fire({ phase = "battle", vsBot = true, turn = 1, maxTurns = 7, side = 1, timeLeft = 30, wave = 1, waves = 4,
				myHp = 1000, myMaxHp = 1000, enemyHp = 1000, enemyMaxHp = 1000, message = "",
				myTowers = { 1, 1, 1 }, enemyTowers = { 1, 1, 1 }, army = { level = 1, power = 1, treasury = 0, nextPrice = 120 } })
			local rs = game:GetService("RunService")
			for frameN = 1, 6 do
				emptyPanels("учебный матч, кадр " .. frameN)
				rs.RenderStepped:__fire(1 / 30)
				rs.Heartbeat:__fire(1 / 30)
			end
			-- На телефоне вместо карточки обучения — узкая полоса под плашкой хода (TutorialStrip)
			local stripFrame = find("TutorialUI", "TutorialStrip")
			if not shown(stripFrame) then
				bad("полоса обучения не появилась в учебном матче")
			else
				local x, y, w, h = rect(stripFrame)
				inside(stripFrame, "полоса обучения")
				if y + h > sz[2] / 2 then
					bad(string.format("полоса обучения спускается к середине экрана, где герой (низ %d)", y + h))
				end
				if shown(find("TutorialUI", "TutorialCard")) then
					bad("на телефоне карточка обучения видна вместе с полосой")
				end
				-- полоса не ложится ни на кнопки, ни на сведения слева (мини-карта, армия)
				local controls = { { stripFrame, "полоса обучения" }, { find("SkillsUI", "Slot_Q"), "умение Q" }, { find("SkillsUI", "Slot_W"), "умение W" } }
				for _, b in ipairs(casButtons) do
					table.insert(controls, b)
				end
				apart(controls)
				print(string.format("-- %d×%d: полоса обучения %d,%d %d×%d", sz[1], sz[2], x, y, w, h))
				-- касание убирает полосу, но короткая цель остаётся; касание по ней возвращает полосу
				local function tap()
					for _, d in ipairs(stripFrame:GetChildren()) do
						if d.ClassName == "TextButton" and d.Text == "" then
							d.MouseButton1Click:__fire()
						end
					end
					rs.RenderStepped:__fire(1 / 30)
				end
				tap() -- «Понятно»
				local full = select(4, rect(stripFrame))
				tap()
				local _, _, gw, gh = rect(stripFrame)
				local label = stripFrame:FindFirstChildOfClass("TextLabel")
				if not shown(stripFrame) or not string.find(label.Text, "Цель", 1, true) then
					bad("после касания цель не осталась на экране: " .. label.Text)
				end
				if gw > w or gh < 44 then
					bad(string.format("короткая цель %d×%d", gw, gh))
				end
				inside(stripFrame, "короткая цель")
				apart(controls)
				tap()
				if string.find(label.Text, "Цель", 1, true) or select(4, rect(stripFrame)) ~= full then
					bad("полоса обучения не открылась снова")
				end
				-- окно решения по армии: подсказки ждут под ним, а не лежат сверху, и потом возвращаются
				local panel = find("BattleUI", "ChoicePanel")
				local was = panel.Visible
				panel.Visible = true
				rs.RenderStepped:__fire(1 / 30)
				for _, name in ipairs({ "TutorialStrip", "TutorialCard", "CampHint" }) do
					if shown(find("TutorialUI", name)) then
						bad("подсказка " .. name .. " лежит на окне решения по армии")
					end
				end
				panel.Visible = was
				rs.RenderStepped:__fire(1 / 30)
				if not shown(stripFrame) then
					bad("полоса обучения не вернулась после окна решения")
				end
				-- лавка гоблина: подсказки урока ждут, пока её закроют (Studio, сборка f99a048)
				local shopWindow = find("ShopUI", "Shop")
				shopWindow.Visible, panel.Visible = true, false
				rs.RenderStepped:__fire(1 / 30)
				for _, name in ipairs({ "TutorialStrip", "TutorialCard", "CampHint", "TutorialPocketBanner", "TutorialRing" }) do
					if shown(find("TutorialUI", name)) then
						bad("подсказка " .. name .. " лежит на лавке гоблина")
					end
				end
				shopWindow.Visible, panel.Visible = false, was
				rs.RenderStepped:__fire(1 / 30)
				if not shown(stripFrame) then
					bad("полоса обучения не вернулась после лавки")
				end
			end
			localPlayer:SetAttribute("TutorialDone", true)
			lobbyState()
			for _ = 1, 2 do
				rs.RenderStepped:__fire(1 / 30)
			end
			matchState()
		end

		-- Лагерь рядом: подсказка лагеря и строка вожака стоят под верхней плашкой, друг на друга и на кнопки не ложатся
		do
			local Fit, rs = require("UiFit"), game:GetService("RunService")
			lobbyState()
			localPlayer:SetAttribute("TutorialDone", false)
			localPlayer:SetAttribute("MatchSide", 1)
			State:__fire({ phase = "battle", vsBot = true, turn = 1, maxTurns = 7, side = 1, timeLeft = 30, wave = 1, waves = 4,
				myHp = 1000, myMaxHp = 1000, enemyHp = 1000, enemyMaxHp = 1000, message = "Передышка. Золото само уходит в казну",
				myTowers = { 1, 1, 1 }, enemyTowers = { 1, 1, 1 }, army = { level = 1, power = 1, treasury = 0, nextPrice = 120 } })
			local was = localPlayer.Character
			local hero, hrp = Instance.new("Model"), Instance.new("Part")
			hrp.Name, hrp.Position, hrp.Parent = "HumanoidRootPart", Vector3.new(0, 3, 0), hero
			localPlayer.Character = hero
			local old = workspace:FindFirstChild("Creeps")
			if old then
				old.Name = "CreepsOld"
			end
			local folder, marker = Instance.new("Folder"), Instance.new("Part")
			folder.Name, folder.Parent = "Creeps", workspace
			marker.Name, marker.Position = "CampMarker", Vector3.new(5, 19, 5)
			marker:SetAttribute("CampKind", "golemBoars")
			marker.Parent = folder
			local boss = Instance.new("Frame") -- место строки вожака (CreepBars): рисует её creeps.luau
			boss.Name, boss.Parent = "BossPlace", pg.BattleMap
			Fit.setSlot("boss", 41)
			local hint = find("TutorialUI", "CampHint")
			local real, shift = os, 0
			os = setmetatable({ clock = function() return real.clock() + shift end }, { __index = real })
			local function pass(sec) -- прошло sec секунд
				for _ = 1, sec * 2 do
					shift += 0.5
					rs.RenderStepped:__fire(0.5)
				end
			end
			-- окно поверх (большая карта): подсказка его ждёт и время не тратит, ни до показа, ни во время
			local map = pg.BattleMapBig
			local function window(sec)
				map.Enabled = true
				pass(sec)
				if shown(hint) then
					bad("подсказка лагеря поверх открытого окна")
				end
				map.Enabled = false
				pass(1)
			end
			window(20)
			if not shown(hint) then
				bad("подсказка лагеря пропала, пока было открыто окно")
			end
			pass(3)
			window(20)
			if not shown(hint) then
				bad("подсказка лагеря не появилась")
			else
				local y, x, w = Fit.slotPlace(pg.BattleMap, "boss")
				boss.AnchorPoint = Vector2.new(x and 0 or 0.5, 0)
				boss.Position = x and UDim2.fromOffset(x, y) or UDim2.new(0.5, 0, 0, y)
				boss.Size = UDim2.fromOffset(w or 360, 41)
				local rows = { { hint, "подсказка лагеря" }, { boss, "строка вожака" }, { find("BattleUI", "Header"), "верхняя плашка" }, { find("BattleUI", "TurnCircle"), "кружок хода" }, { find("BattleUI", "ScoreMine"), "очки своей армии" }, { find("BattleUI", "ScoreEnemy"), "очки армии врага" }, { find("BattleUI", "ScoreRow"), "очки армий" }, { find("BattleUI", "NewsLine"), "новость боя" },
					{ find("SkillsUI", "Slot_Q"), "умение Q" }, { find("SkillsUI", "Slot_W"), "умение W" } }
				if shown(find("TutorialUI", "TutorialStrip")) then
					table.insert(rows, { find("TutorialUI", "TutorialStrip"), "полоса обучения" })
				end
				rs.Heartbeat:__fire(1 / 30) -- на самом низком экране очки армий уходят, пока сверху две строки (DraftUI)
				inside(hint, "подсказка лагеря")
				apart(rows)
				local _, hy, _, hh = rect(hint)
				print(string.format("-- %d×%d: строка вожака y %d, подсказка лагеря до y %d", sz[1], sz[2], y, hy + hh))
			end
			boss:Destroy()
			Fit.setSlot("boss", nil)
			folder:Destroy()
			if old then
				old.Name = "Creeps"
			end
			localPlayer.Character = was
			localPlayer:SetAttribute("TutorialDone", true)
			lobbyState()
			rs.RenderStepped:__fire(1 / 30)
			matchState()
		end

		-- Метки трёх лагерей своей стороны. Возвращает set (set(1, false) — волков победили) и уборку
		local function campMarkers()
			local creeps = workspace:FindFirstChild("Creeps")
			if creeps then
				creeps.Name = "CreepsOld"
			end
			local folder, bills = Instance.new("Folder"), {}
			folder.Name, folder.Parent = "Creeps", workspace
			for level = 1, 3 do
				local marker = Instance.new("Part")
				marker.Name, marker.Position = "CampMarker", Vector3.new(0, 3, 900)
				marker:SetAttribute("CampSide", 1)
				marker:SetAttribute("CampLevel", level)
				marker.Parent = folder
				bills[level] = Instance.new("BillboardGui")
				bills[level].Enabled, bills[level].Parent = true, marker
			end
			return function(level, alive)
				bills[level].Enabled = alive
			end, function()
				folder:Destroy()
				if creeps then
					creeps.Name = "Creeps"
				end
			end
		end

		-- Весь урок по шагам настоящим обработчиком кадра: на каждом шаге свой текст, а стрелка стоит над своей целью
		do
			local rs, prompts = game:GetService("RunService"), game:GetService("ProximityPromptService")
			local T, Cfg = require("Tutorial"), require("Config")
			local cas = game:GetService("ContextActionService")
			local button0 = rawget(cas, "GetButton")
			rawset(cas, "GetButton", function() -- кнопок боя Roblox в превью нет, как на компьютере
				return nil
			end)
			local names = { "TutorialDone", "MatchSide", "Pocket", "CD_Q", "CD_W", "XP", "HeroLevel", "Shards", "Depositing", "Skill_Q", "Skill_W", "Gunner" }
			local keep = {}
			for _, n in ipairs(names) do
				keep[n] = localPlayer:GetAttribute(n)
			end
			local was = localPlayer.Character
			local hero, hrp = Instance.new("Model"), Instance.new("Part")
			hrp.Name, hrp.Position, hrp.Parent = "HumanoidRootPart", Vector3.new(0, 3, 0), hero
			localPlayer.Character = hero
			lobbyState()
			for n, v in pairs({ TutorialDone = false, Pocket = 0, XP = 0, HeroLevel = 1, Shards = 0, Skill_Q = "A", Skill_W = "A" }) do
				localPlayer:SetAttribute(n, v)
			end
			localPlayer:SetAttribute("CD_Q", nil)
			localPlayer:SetAttribute("CD_W", nil)
			localPlayer:SetAttribute("MatchSide", 1)
			local camps = 0 -- зачищенные лагеря, тоже считает сервер
			local gave, votes = 0, 0 -- личный взнос и решения считает сервер
			local function say(phase, towers, army)
				State:__fire({ phase = phase, matchId = 800, vsBot = true, lesson = true, gave = gave, votes = votes, camps = camps, turn = 1, side = 1, timeLeft = 30, wave = 1, waves = 4,
					myHp = 1000, myMaxHp = 1000, enemyHp = 1000, enemyMaxHp = 1000, message = "",
					myTowers = towers or { 1, 1, 1 }, enemyTowers = { 1, 1, 1 }, army = army or { level = 1, power = 1, treasury = 14, nextPrice = 30 } })
			end
			local function pressPrompt(name)
				local p = Instance.new("ProximityPrompt")
				p.Name = name
				prompts.PromptTriggered:__fire(p, localPlayer)
			end
			local pointer, seen = localPlayer.PlayerGui:FindFirstChild("TutorialPointer"), {}
			-- at — цель стрелки: имя для Tutorial.place, false — стрелки нет, nil — всё равно
			local function step(id, at)
				rs.RenderStepped:__fire(1 / 30)
				rs.RenderStepped:__fire(1 / 30)
				seen[id] = true
				local s, box = T.STEPS[id], find("TutorialUI", touch and "TutorialStrip" or "TutorialCard")
				local found = false
				for _, d in ipairs(box:GetDescendants()) do
					found = found or d.ClassName == "TextLabel" and string.find(d.Text, s.title, 1, true) ~= nil
				end
				if not s.compact and not (shown(box) and found) then
					bad("урок, шаг " .. id .. ": подсказки нет на экране")
				end
				if at then
					local x, z = T.place(Cfg, 1, at)
					if not pointer.Enabled or math.abs(pointer.Adornee.Position.X - x) > 1 or math.abs(pointer.Adornee.Position.Z - z) > 1 then
						bad("урок, шаг " .. id .. ": стрелка не над целью «" .. at .. "»")
					end
				elseif at == false and pointer.Enabled then
					bad("урок, шаг " .. id .. ": лишняя стрелка")
				end
			end
			local function atCannon(where)
				rs.RenderStepped:__fire(1 / 30)
				local near = false
				for slot = 1, 2 do
					local x, z = T.place(Cfg, 1, "cannon", 1, require("BattleSim").new(Cfg).laneZ, slot)
					near = near or pointer.Enabled and math.abs(pointer.Adornee.Position.X - x) < 1 and math.abs(pointer.Adornee.Position.Z - z) < 1
				end
				if not near then
					bad(where .. ": стрелка не ведёт к целой пушке")
				end
			end
			say("battle")
			step("intro", false)
			for _, d in ipairs(find("TutorialUI", touch and "TutorialStrip" or "TutorialCard"):GetDescendants()) do
				if d.ClassName == "TextButton" and d.Text == (touch and "" or "Понятно") then
					d.MouseButton1Click:__fire()
				end
			end
			step("move", "camp1")
			-- телефон: раскрыли плашку хода — полоса и круг джойстика не лежат на ней, свернули — вернулись
			if touch and require("UiFit").compact(localPlayer.PlayerGui.BattleUI) then
				local header, tap = find("BattleUI", "Header"), nil
				for _, d in ipairs(header:GetChildren()) do
					if d.ClassName == "TextButton" and d.Text == "" then
						tap = d
					end
				end
				local hints = { find("TutorialUI", "TutorialStrip"), find("TutorialUI", "StickGhost") }
				for _, open in ipairs({ true, false }) do
					tap.Activated:__fire()
					rs.RenderStepped:__fire(1 / 30)
					for _, h in ipairs(hints) do
						if shown(h) == open then
							bad("плашка хода " .. (open and "раскрыта, а поверх неё " or "свёрнута, а не вернулась ") .. h.Name)
						end
					end
					if open and shown(find("TutorialUI", "TutorialPocketBanner")) then
						bad("напоминание про карман поверх раскрытой плашки хода")
					end
				end
			end
			local cx, cz = T.place(Cfg, 1, "camp1")
			hrp.Position = Vector3.new(cx, 3, cz)
			step("fight", "camp1")
			local real, shift = os, 0
			os = setmetatable({ clock = function() return real.clock() + shift end }, { __index = real })
			local function pass(sec) -- прошло sec секунд
				for _ = 1, sec * 2 do
					shift += 0.5
					rs.RenderStepped:__fire(0.5)
				end
			end
			if touch and require("UiFit").compact(localPlayer.PlayerGui.BattleUI) then
				-- подсказка лагеря на 12 секунд встаёт на место полосы: полный текст про удар приходит после неё
				local creeps = workspace:FindFirstChild("Creeps")
				if creeps then
					creeps.Name = "CreepsOld"
				end
				local folder, marker = Instance.new("Folder"), Instance.new("Part")
				folder.Name, folder.Parent = "Creeps", workspace
				marker.Name, marker.Position = "CampMarker", Vector3.new(cx, 3, cz)
				marker:SetAttribute("CampKind", "wolves")
				marker.Parent = folder
				pass(6)
				if shown(find("TutorialUI", "CampHint")) or not shown(find("TutorialUI", "TutorialStrip")) then
					bad("урок, шаг fight: подсказка лагеря закрыла полосу, прежде чем её прочли")
				end
				pass(2)
				if not shown(find("TutorialUI", "CampHint")) then
					bad("урок, шаг fight: нет подсказки лагеря")
				end
				-- мельком прошёл мимо голема: про него ещё скажем, про волков прочитали — больше нет
				pass(4)
				local text = find("TutorialUI", "CampHint")
				local golem = marker:Clone()
				golem.Position = Vector3.new(cx + 40, 3, cz)
				golem:SetAttribute("CampKind", "golem")
				golem.Parent = folder
				marker.Position = Vector3.new(cx - 40, 3, cz) -- героя отнесло от волков, до голема 35 стадов
				hrp.Position = Vector3.new(cx + 5, 3, cz)
				pass(2)
				if text.Text == T.CAMP_HINTS.golem then
					bad("урок, шаг fight: подсказка голема, хотя герой не у него")
				end
				marker.Position = Vector3.new(cx, 3, cz)
				hrp.Position = Vector3.new(cx + 40, 3, cz)
				pass(3) -- в подсказке голема две фразы: за три секунды не прочесть
				if text.Text ~= T.CAMP_HINTS.golem then
					bad("подсказка лагеря не сменилась у голема")
				end
				hrp.Position = Vector3.new(cx, 3, cz + 100)
				golem:SetAttribute("CampKind", "boars")
				hrp.Position = Vector3.new(cx + 40, 3, cz)
				pass(1)
				golem:SetAttribute("CampKind", "golem")
				pass(1)
				if text.Text ~= T.CAMP_HINTS.golem or not shown(text) then
					bad("подсказку голема не прочитали, а второй раз она не пришла")
				end
				hrp.Position = Vector3.new(cx, 3, cz)
				pass(12)
				step("fight", "camp1")
				local _, _, _, high = rect(find("TutorialUI", "TutorialStrip"))
				if high > 44 then
					bad("урок, шаг fight: прочитанный текст про удар мелькает после подсказки лагеря")
				end
				-- золото уже в кармане: подсказка соседнего лагеря уступает «Золото — в казну» и заново не приходит
				golem:SetAttribute("CampKind", "boars")
				hrp.Position = Vector3.new(cx + 40, 3, cz)
				pass(1)
				if text.Text ~= T.CAMP_HINTS.boars or not shown(text) then
					bad("подсказка кабанов не пришла")
				end
				say("battle", nil, { level = 1, power = 1, treasury = 29, nextPrice = 30 })
				localPlayer:SetAttribute("Pocket", 1)
				step("carry", "treasury")
				pass(3)
				if shown(text) or not shown(find("TutorialUI", "TutorialStrip")) then
					bad("урок, шаг carry: подсказка соседнего лагеря закрыла полосу про золото")
				end
				localPlayer:SetAttribute("Pocket", 0)
				say("battle")
				hrp.Position = Vector3.new(cx, 3, cz)
				folder:Destroy()
				if creeps then
					creeps.Name = "Creeps"
				end
			end
			do -- волков победили без новичка: к кабанам, победили и их — к пушке; золота башни хватает — к казне
				local set, clean = campMarkers()
				set(1, false)
				step("fight", "camp2")
				set(2, false)
				step("regrow")
				atCannon("урок, зверей победили другие")
				clean()
				say("battle", nil, { level = 1, power = 1, treasury = 29, nextPrice = 30 })
				localPlayer:SetAttribute("Pocket", 1)
				step("carry", "treasury")
				localPlayer:SetAttribute("Pocket", 0)
				say("battle")
			end
			localPlayer:SetAttribute("XP", 5)
			step("fight", "camp1") -- убит один волк
			localPlayer:SetAttribute("Pocket", 1) -- а золото и опыт дала башня
			localPlayer:SetAttribute("XP", 9)
			say("battle")
			step("fight", "camp1")
			localPlayer:SetAttribute("Shards", 1) -- осколки за лагерь пришли раньше, чем сервер его засчитал
			step("fight", "camp1")
			camps = 1
			say("battle")
			step("deposit", "treasury")
			localPlayer:SetAttribute("Pocket", 0)
			step("grow", "camp2") -- доля золота вышла нулевой: сдавать нечего
			localPlayer:SetAttribute("Pocket", 1)
			-- вышел и вернулся в тот же бой: урок продолжается с того же места
			lobbyState()
			rs.RenderStepped:__fire(1 / 30)
			localPlayer:SetAttribute("MatchSide", 1)
			say("battle")
			step("deposit", "treasury")
			localPlayer:SetAttribute("Shards", 0)
			step("deposit", "treasury")
			localPlayer:SetAttribute("Pocket", 0)
			-- казна выросла, а карман у клиента ещё полный (сообщения пришли в другом порядке): шаг всё равно засчитан
			localPlayer:SetAttribute("Pocket", 1)
			say("battle", nil, { level = 1, power = 1, treasury = 20, nextPrice = 30 })
			step("deposit", "treasury") -- это доход башни, а не взнос игрока
			gave = 14
			say("battle", nil, { level = 1, power = 1, treasury = 28, nextPrice = 30 })
			localPlayer:SetAttribute("Pocket", 0)
			step("skill", false)
			do -- карточки выбора армии на экране: «Нажмите Q» ждёт и на компьютере
				local panel = find("BattleUI", "ChoicePanel")
				local was = panel.Visible
				panel.Visible = true
				rs.RenderStepped:__fire(1 / 30)
				if shown(find("TutorialUI", touch and "TutorialStrip" or "TutorialCard")) then
					bad("урок, шаг skill: карточка рядом с выбором армии")
				end
				panel.Visible = was
				step("skill", false)
			end
			localPlayer:SetAttribute("CD_Q", 1)
			step("grow", "camp2")
			do -- оба лагеря побеждены: не на пустую поляну, а к пушке; звери вернулись — ведём снова
				local set, clean = campMarkers()
				set(1, false)
				set(2, false)
				step("regrow")
				atCannon("урок, шаг regrow")
				localPlayer:SetAttribute("Pocket", 1)
				step("deposit", "treasury") -- золото на руках: сначала казна
				localPlayer:SetAttribute("Pocket", 0)
				set(1, true)
				step("grow", "camp1")
				clean()
				step("grow", "camp2")
			end
			do -- занятая пушка: ведём к соседней; заняты или пали все — только укрепить
				local arena = Instance.new("Folder")
				local old = workspace:FindFirstChild("Arena")
				if old then
					old.Name = "ArenaOld"
				end
				arena.Name, arena.Parent = "Arena", workspace
				local prompts1 = {}
				for slot = 1, 2 do
					local gun, prompt = Instance.new("Model"), Instance.new("ProximityPrompt")
					gun.Name, prompt.Name, prompt.ActionText = "Cannon1_1_" .. slot, "Cannon", "Подняться к пушке"
					prompt.Parent, gun.Parent = gun, arena
					prompts1[slot] = prompt
				end
				for slot = 1, 2 do
					say("battle", { 0.8, 0.2, 0.2 })
					prompts1[slot].ActionText = "Занято"
					step("defense")
					local _, z = T.place(Cfg, 1, "cannon", 1, require("BattleSim").new(Cfg).laneZ, 3 - slot)
					if not pointer.Enabled or math.abs(pointer.Adornee.Position.Z - z) > 1 then
						bad("урок, шаг defense: стрелка ведёт к занятой пушке")
					end
					prompts1[slot].ActionText = "Подняться к пушке"
				end
				prompts1[1].ActionText, prompts1[2].ActionText = "Занято", "Занято"
				step("fortify", false)
				prompts1[2].ActionText = "Подняться к пушке"
				say("battle", { 0.45, 0.2, 0.2 }) -- половины прочности нет, а пушка стоит
				step("defense")
				local _, z = T.place(Cfg, 1, "cannon", 1, require("BattleSim").new(Cfg).laneZ, 2)
				if not pointer.Enabled or math.abs(pointer.Adornee.Position.Z - z) > 1 then
					bad("урок, шаг defense: стрелка не ведёт к последней пушке побитой линии")
				end
				arena:ClearAllChildren()
				say("battle", { 0.4, 0.4, 0.4 })
				step("fortify", false)
				arena:Destroy()
				if old then
					old.Name = "Arena"
				end
			end
			do -- герой погиб: стрелки нет до возрождения
				say("battle", { 0.8, 1, 1 })
				local hum = Instance.new("Humanoid")
				hum.Health, hum.Parent = 0, hero
				step("defense", false)
				hum:Destroy()
			end
			say("battle", { 0.8, 1, 1 })
			step("defense")
			pressPrompt("Cannon") -- сервер отказал: место занял напарник
			step("defense")
			if touch then
				localPlayer:SetAttribute("Gunner", 1)
				localPlayer:SetAttribute("Gunner", nil)
			else
				localPlayer:SetAttribute("Fortified", (localPlayer:GetAttribute("Fortified") or 0) + 1)
			end
			say("pause")
			step("pause", false)
			say("battle")
			localPlayer:SetAttribute("HeroLevel", Cfg.HeroClasses.unlock.W)
			step("skillF", false)
			localPlayer:SetAttribute("Pocket", 30)
			pass(26)
			if shown(find("TutorialUI", "TutorialPocketBanner")) then
				bad("урок, шаг skillF: рядом просьба про карман")
			end
			localPlayer:SetAttribute("Pocket", 0)
			step("skillF", false)
			localPlayer:SetAttribute("CD_W", 1)
			do -- герою третьего уровня: к живому голему, через 25 секунд к пушке; бьётся с ним — не отзываем
				local set, clean = campMarkers()
				set(1, false)
				set(2, false)
				localPlayer:SetAttribute("HeroLevel", 3)
				step("strong", "camp3")
				local gx, gz = T.place(Cfg, 1, "camp3")
				hrp.Position = Vector3.new(gx, 3, gz)
				pass(40)
				step("strong", "camp3")
				hrp.Position = Vector3.new(cx, 3, cz) -- стоит у пустых волков, до голема 42 стада
				say("pause") -- ворота закрыты: стрелки в лес нет, срок шага стоит
				step("rest", false)
				pass(40)
				step("rest", false)
				say("battle")
				pass(20)
				step("strong", "camp3")
				pass(10)
				step("regrow")
				atCannon("урок, голем по силам, но не пошёл")
				localPlayer:SetAttribute("Gunner", 1)
				step("regrow", false) -- уже за пушкой
				localPlayer:SetAttribute("Gunner", nil)
				clean()
				hrp.Position = Vector3.new(cx, 3, cz)
			end
			localPlayer:SetAttribute("Shards", 1)
			localPlayer:SetAttribute("Pocket", 1)
			step("grow", "camp2") -- золото на руках: в лавку не зовём
			localPlayer:SetAttribute("Pocket", 0)
			step("grow", "camp2") -- на вещь ещё не хватает
			localPlayer:SetAttribute("Shards", 3)
			step("shop", false)
			do
				local ring, button = find("TutorialUI", "TutorialRing"), find("ShopRow", "OpenShop")
				local bx, by, bw, bh = rect(button)
				local at, size = button.AbsolutePosition, button.AbsoluteSize
				button.AbsolutePosition, button.AbsoluteSize = Vector2.new(bx, by), Vector2.new(bw, bh) -- заглушка места не считает
				rs.RenderStepped:__fire(1 / 30)
				if not shown(ring) or math.abs(ring.Position.X.Offset + 6 - bx) > 1 or math.abs(ring.Size.X.Offset - 12 - bw) > 1 then
					bad("урок, шаг shop: кнопка магазина не обведена")
				end
				button.AbsolutePosition, button.AbsoluteSize = at, size
			end
			localPlayer:SetAttribute("Shards", 0) -- купили, где бы герой ни был
			step("grow", "camp2")
			say("battle", nil, { level = 1, power = 1, treasury = 28, nextPrice = 30 })
			localPlayer:SetAttribute("Pocket", 1)
			step("grow", "camp2")
			localPlayer:SetAttribute("Pocket", 2) -- 28 в казне и 2 в кармане: хватает на 30
			step("carry", "treasury")
			if shown(find("TutorialUI", "TutorialPocketBanner")) then
				bad("урок, шаг carry: то же самое повторяет плашка про карман")
			end
			localPlayer:SetAttribute("Pocket", 0)
			local choice = { level = 2, timeLeft = 10, options = { { name = "Копейщик" }, { name = "Лучник" } } }
			say("battle", nil, { level = 1, power = 1, treasury = 30, nextPrice = 30, choice = choice })
			step("choice", false)
			do -- подпись и стрелка у окна выбора не уходят за экран
				local panel, ring = find("BattleUI", "ChoicePanel"), find("TutorialUI", "TutorialRing")
				local line, screen = panel:FindFirstChild("Focus"), find("TutorialUI", "TutorialRing").Parent
				local open, keepSizes = panel.Visible, {}
				panel.Visible = true
				for _, o in ipairs({ panel, line }) do -- заглушка места не считает
					keepSizes[o] = { o.AbsolutePosition, o.AbsoluteSize }
					local x, y, w, h = rect(o)
					o.AbsolutePosition, o.AbsoluteSize = Vector2.new(x, y), Vector2.new(w, h)
				end
				keepSizes[screen] = { screen.AbsolutePosition, screen.AbsoluteSize }
				screen.AbsoluteSize = Vector2.new(sz[1], sz[2])
				rs.RenderStepped:__fire(1 / 30)
				local caption, arrow = nil, nil
				for _, d in ipairs(ring:GetChildren()) do
					if d.ClassName == "TextLabel" then
						if d.Text == "▼" then arrow = d else caption = d end
					end
				end
				if not shown(ring) or not shown(caption) then
					bad("урок, шаг choice: окно не обведено или без подписи")
				else
					local low = ring.Position.Y.Offset + caption.Position.Y.Scale * ring.Size.Y.Offset + caption.Position.Y.Offset + caption.Size.Y.Offset
					if low > sz[2] then
						bad("урок, шаг choice: подпись ниже экрана, " .. low)
					end
					if arrow.Visible and ring.Position.Y.Offset < 48 then
						bad("урок, шаг choice: стрелка выше экрана")
					end
				end
				for o, k in pairs(keepSizes) do
					o.AbsolutePosition, o.AbsoluteSize = k[1], k[2]
				end
				panel.Visible = open
			end
			-- решение приняли за игрока: урок ждёт следующего, а совет про лес в это время приходит
			do
				local matches = fakeProfile.stats.matches
				fakeProfile.stats.matches = 0
				RS.ProfileRemotes.Snapshot.OnClientEvent:__fire({ profile = fakeProfile, status = "ok" })
				say("battle", nil, { level = 2, power = 1, treasury = 0, nextPrice = 60 })
				local x, z = T.place(Cfg, 1, "camp1")
				local came = false
				for _ = 1, 50 do
					pass(1)
					came = came or shown(find("TutorialUI", "TutorialPocketBanner")) and pointer.Enabled
						and math.abs(pointer.Adornee.Position.X - x) < 1 and math.abs(pointer.Adornee.Position.Z - z) < 1
				end
				if not came then
					bad("урок: решение армии пропущено, и ни совета, ни стрелки")
				end
				fakeProfile.stats.matches = matches
				RS.ProfileRemotes.Snapshot.OnClientEvent:__fire({ profile = fakeProfile, status = "ok" })
				say("battle", nil, { level = 1, power = 1, treasury = 30, nextPrice = 30, choice = choice })
				step("choice", false)
			end
			votes = 1 -- карточку нажали в последний миг: окно уже закрылось, но решение принял игрок
			say("battle", nil, { level = 2, power = 1, treasury = 0, nextPrice = 60 })
			step("finish", false)
			do -- «Основы пройдены» ждёт закрытия окна и потом гаснет сама
				local real, shift = os, 0
				os = setmetatable({ clock = function() return real.clock() + shift end }, { __index = real })
				local map = localPlayer.PlayerGui.BattleMapBig
				map.Enabled = true
				for _ = 1, 40 do
					shift += 0.5
					rs.RenderStepped:__fire(0.5)
				end
				map.Enabled = false
				step("finish", false)
				for _ = 1, 2 * T.FINISH_TIME + 2 do
					shift += 0.5
					rs.RenderStepped:__fire(0.5)
				end
				if shown(find("TutorialUI", touch and "TutorialStrip" or "TutorialCard")) then
					bad("«Основы пройдены» не погасла")
				end
			end
			for id in pairs(T.STEPS) do
				assert(seen[id], "ui: шаг урока «" .. id .. "» не проверен")
			end
			lobbyState()
			for _, n in ipairs(names) do
				localPlayer:SetAttribute(n, keep[n])
			end
			rawset(cas, "GetButton", button0)
			localPlayer.Character = was
			rs.RenderStepped:__fire(1 / 30)
		end

		-- Советы первых боёв против живого соперника: лес через 45 с без добычи, малый взнос, Рог. Каждый раз один
		do
			local rs = game:GetService("RunService")
			local real, shift = os, 0
			os = setmetatable({ clock = function() return real.clock() + shift end }, { __index = real })
			local function pass(sec) -- прошло sec секунд, кадры раз в полсекунды
				for _ = 1, sec * 2 do
					shift += 0.5
					rs.RenderStepped:__fire(0.5)
				end
			end
			local keep = {}
			for _, n in ipairs({ "TutorialDone", "MatchSide", "Pocket", "HornOpen", "CD_Horn", "Depositing" }) do
				keep[n] = localPlayer:GetAttribute(n)
				localPlayer:SetAttribute(n, nil)
			end
			local matches, byMode = fakeProfile.stats.matches, fakeProfile.stats.byMode
			local banner, pointer = find("TutorialUI", "TutorialPocketBanner"), localPlayer.PlayerGui:FindFirstChild("TutorialPointer")
			local ring, horn = find("TutorialUI", "TutorialRing"), find("HornUI", "Horn")
			local function begin(played, id, wins)
				lobbyState()
				fakeProfile.stats.matches = played + 2 -- и два учебных: в счёт не идут
				fakeProfile.stats.byMode = { bot = { matches = played, wins = wins or 0 }, tutorial = { matches = 2, wins = 2 } }
				RS.ProfileRemotes.Snapshot.OnClientEvent:__fire({ profile = fakeProfile, status = "ok" })
				for n, v in pairs({ TutorialDone = true, MatchSide = 1, Pocket = 0 }) do
					localPlayer:SetAttribute(n, v)
				end
				State:__fire({ phase = "battle", matchId = id, vsBot = false, gave = 0, votes = 0, turn = 1, side = 1, timeLeft = 30, wave = 1, waves = 4,
					myHp = 1000, myMaxHp = 1000, enemyHp = 1000, enemyMaxHp = 1000, message = "",
					myTowers = { 1, 1, 1 }, enemyTowers = { 1, 1, 1 }, army = { level = 1, power = 1, treasury = 0, nextPrice = 200 } })
			end
			local function says(words, at)
				if not shown(banner) or not string.find(banner.Text, words, 1, true) then
					bad("первый бой: нет совета «" .. words .. "»")
					return
				end
				inside(banner, "совет первого боя")
				textFits(banner, "совет первого боя")
				local rows = { { banner, "совет первого боя" }, { find("BattleUI", "Header"), "верхняя плашка" }, { find("BattleUI", "TurnCircle"), "кружок хода" }, { find("BattleUI", "ScoreMine"), "очки своей армии" }, { find("BattleUI", "ScoreEnemy"), "очки армии врага" }, { find("BattleUI", "ScoreRow"), "очки армий" }, { find("BattleUI", "NewsLine"), "новость боя" },
					{ find("SkillsUI", "Slot_Q"), "умение Q" }, { find("SkillsUI", "Slot_W"), "умение W" } }
				if shown(horn) then
					table.insert(rows, { horn, "иконка Рога" })
				end
				apart(rows)
				if at then
					local x, z = require("Tutorial").place(require("Config"), 1, at)
					if not pointer.Enabled or math.abs(pointer.Adornee.Position.X - x) > 1 or math.abs(pointer.Adornee.Position.Z - z) > 1 then
						bad("первый бой: стрелка не над целью «" .. at .. "»")
					end
				end
			end
			begin(0)
			pass(40)
			if shown(banner) then
				bad("первый бой: совет раньше 45 секунд")
			end
			pass(7)
			says("зверей в лесу", "camp1")
			pass(14)
			if shown(banner) or pointer.Enabled then
				bad("первый бой: совет про лес не погас")
			end
			pass(60)
			if shown(banner) then
				bad("первый бой: совет про лес второй раз")
			end
			do -- волки и кабаны побеждены: каждый ход один раз зовём к пушке
				local folder = Instance.new("Folder")
				local old = workspace:FindFirstChild("Creeps")
				if old then
					old.Name = "CreepsOld"
				end
				folder.Name, folder.Parent = "Creeps", workspace
				local golem = nil
				for level = 1, 3 do
					local marker, bill = Instance.new("Part"), Instance.new("BillboardGui")
					golem = bill
					marker.Name, marker.Position = "CampMarker", Vector3.new(0, 3, 900)
					marker:SetAttribute("CampSide", 1)
					marker:SetAttribute("CampLevel", level)
					bill.Enabled, bill.Parent, marker.Parent = false, marker, folder
				end
				local level = localPlayer:GetAttribute("HeroLevel")
				localPlayer:SetAttribute("HeroLevel", 1)
				pass(1)
				says("армии с пушки")
				if not pointer.Enabled then
					bad("первый бой: стрелка не ведёт к пушке")
				end
				localPlayer:SetAttribute("Gunner", 1)
				pass(1)
				if shown(banner) or pointer.Enabled then
					bad("первый бой: герой за пушкой, а к ней всё ещё зовут")
				end
				localPlayer:SetAttribute("Gunner", nil)
				pass(30)
				if shown(banner) then
					bad("первый бой: к пушке зовут второй раз за ход")
				end
				-- герой дорос до голема, голем жив: новый ход зовёт к нему, а победили и его — к пушке
				golem.Enabled = true
				localPlayer:SetAttribute("HeroLevel", 3)
				State:__fire({ phase = "battle", vsBot = false, gave = 0, votes = 0, turn = 2, side = 1, timeLeft = 30, wave = 1, waves = 4,
					myHp = 1000, myMaxHp = 1000, enemyHp = 1000, enemyMaxHp = 1000, message = "",
					myTowers = { 1, 1, 1 }, enemyTowers = { 1, 1, 1 }, army = { level = 1, power = 1, treasury = 0, nextPrice = 200 } })
				pass(1)
				says("лагерь 3", "camp3")
				golem.Enabled = false
				pass(1)
				says("армии с пушки")
				pass(30)
				localPlayer:SetAttribute("HeroLevel", level)
				folder:Destroy()
				if old then
					old.Name = "Creeps"
				end
			end
			localPlayer:SetAttribute("Pocket", 5)
			pass(22)
			says("даже если его мало", "treasury")
			local hx, hy, hw, hh = rect(horn)
			horn.AbsolutePosition, horn.AbsoluteSize = Vector2.new(hx, hy), Vector2.new(hw, hh) -- заглушка их не считает
			localPlayer:SetAttribute("HornOpen", true)
			pass(1)
			says("все три линии")
			local rx, ry = rect(ring)
			if not shown(ring) or math.abs(rx + 6 - hx) > 1 or math.abs(ry + 6 - hy) > 1 then
				bad("первый бой: Рог не обведён")
			end
			localPlayer:SetAttribute("CD_Horn", workspace:GetServerTimeNow() + 300)
			pass(1)
			if shown(banner) or shown(ring) then
				bad("первый бой: в Рог протрубили, а совет остался")
			end
			localPlayer:SetAttribute("HornOpen", nil)
			-- советы новичка кончились, а про Рог говорим раз за матч; с пятнадцати побед молчим
			for i, wins in ipairs({ 14, 15 }) do
				localPlayer:SetAttribute("CD_Horn", nil)
				begin(40, 919 + i, wins)
				pass(47)
				if shown(banner) then
					bad("Рог: после советов новичка виден совет «" .. banner.Text .. "»")
				end
				localPlayer:SetAttribute("HornOpen", true)
				pass(1)
				if wins == 14 then
					says("все три линии")
					pass(30)
				end
				if shown(banner) or shown(ring) then
					bad("Рог: совет лишний, побед " .. wins)
				end
				localPlayer:SetAttribute("CD_Horn", workspace:GetServerTimeNow() + 300)
				pass(1)
				localPlayer:SetAttribute("CD_Horn", nil)
				pass(1)
				if shown(banner) or shown(ring) then
					bad("Рог: перезарядился, и совет пришёл второй раз, побед " .. wins)
				end
				localPlayer:SetAttribute("HornOpen", nil)
			end
			do -- советы новичка кончились, но Среднего ещё не победил: в бою с ним они идут, в остальных боях нет
				local byBot = fakeProfile.stats.byBot
				for i, c in ipairs({ { "Средний", 0, true }, { "Средний", 1 }, { "Сложный", 0 }, { "Лёгкий", 0 }, { nil, 0 } }) do
					local level, won, want = c[1], c[2], c[3]
					fakeProfile.stats.byBot = { normal = { matches = 1, wins = won } }
					begin(20, 930 + i, 5)
					State:__fire({ phase = "battle", matchId = 930 + i, vsBot = level ~= nil, botLevel = level, gave = 0, votes = 0, turn = 1, side = 1, timeLeft = 30,
						wave = 1, waves = 4, myHp = 1000, myMaxHp = 1000, enemyHp = 1000, enemyMaxHp = 1000, message = "",
						myTowers = { 1, 1, 1 }, enemyTowers = { 1, 1, 1 }, army = { level = 1, power = 1, treasury = 0, nextPrice = 200 } })
					pass(47)
					if want then
						says("зверей в лесу", "camp1")
					elseif shown(banner) then
						bad("бой «" .. tostring(level) .. "», побед над Средним " .. won .. ": лишний совет «" .. banner.Text .. "»")
					end
				end
				fakeProfile.stats.byBot = byBot
			end
			-- большая карта и обычное напоминание про карман не тратят совет: он приходит после них, один раз за матч
			local map = localPlayer.PlayerGui:FindFirstChild("BattleMapBig")
			begin(0, 901)
			pass(47)
			says("зверей в лесу", "camp1")
			map.Enabled = true
			pass(1)
			if shown(banner) then
				bad("первый бой: совет поверх большой карты")
			end
			pass(19)
			map.Enabled = false
			pass(1)
			says("зверей в лесу", "camp1")
			begin(0, 901)
			pass(47)
			if shown(banner) and string.find(banner.Text, "зверей в лесу", 1, true) then -- к пушке позвать уже можно
				bad("первый бой: вернулся в тот же матч, а совет повторился")
			end
			begin(0, 902)
			local function treasury(gold)
				State:__fire({ phase = "battle", matchId = 902, vsBot = false, gave = 0, votes = 0, turn = 1, side = 1, timeLeft = 30, wave = 1, waves = 4,
					myHp = 1000, myMaxHp = 1000, enemyHp = 1000, enemyMaxHp = 1000, message = "",
					myTowers = { 1, 1, 1 }, enemyTowers = { 1, 1, 1 }, army = { level = 1, power = 1, treasury = gold, nextPrice = 200 } })
			end
			local cas = game:GetService("ContextActionService")
			local button0 = rawget(cas, "GetButton")
			rawset(cas, "GetButton", function() -- кнопок боя Roblox в превью нет
				return nil
			end)
			treasury(196)
			localPlayer:SetAttribute("Pocket", 5)
			pass(40)
			says("уровень армии", "treasury")
			localPlayer:SetAttribute("AtBase", true) -- уже на базе: золото уходит само, звать некуда
			rs.RenderStepped:__fire(1 / 30)
			if shown(banner) or pointer.Enabled then
				bad("герой на базе, а его всё ещё зовут отнести золото")
			end
			localPlayer:SetAttribute("AtBase", nil)
			rs.RenderStepped:__fire(1 / 30)
			do -- окно способностей открыто: полоса легла бы на его заголовок
				local window = find("SkillsModal", "Upgrade")
				local was, size = window.Visible, window.AbsoluteSize
				window.Visible, window.AbsoluteSize = true, Vector2.new(300, 200) -- заглушка размера не считает
				rs.RenderStepped:__fire(1 / 30)
				if shown(banner) then
					bad("полоса про карман поверх окна способностей")
				end
				window.Visible, window.AbsoluteSize = was, size
				rs.RenderStepped:__fire(1 / 30)
				says("уровень армии", "treasury")
			end
			treasury(0) -- уровень купил напарник: золота снова мало
			pass(1)
			says("даже если его мало", "treasury")
			rawset(cas, "GetButton", button0)
			-- передышка: ворота закрыты, в лес зовём с начала хода; не пошёл — через 45 секунд к пушке
			localPlayer:SetAttribute("Pocket", 0)
			begin(0, 903)
			local function phase(name)
				State:__fire({ phase = name, matchId = 903, vsBot = false, gave = 0, votes = 0, turn = 1, side = 1, timeLeft = 30, wave = 1, waves = 4,
					myHp = 1000, myMaxHp = 1000, enemyHp = 1000, enemyMaxHp = 1000, message = "",
					myTowers = { 1, 1, 1 }, enemyTowers = { 1, 1, 1 }, army = { level = 1, power = 1, treasury = 0, nextPrice = 200 } })
			end
			phase("pause")
			pass(50)
			if shown(banner) or pointer.Enabled then
				bad("передышка: совет зовёт за закрытые ворота")
			end
			phase("battle")
			pass(1)
			says("зверей в лесу", "camp1")
			phase("pause")
			pass(20)
			if shown(banner) then
				bad("передышка: совет про лес не спрятался")
			end
			phase("battle")
			pass(1)
			says("зверей в лесу", "camp1")
			pass(40)
			if shown(banner) then
				bad("первый бой: ход только начался, а в лес не ждут")
			end
			pass(6)
			says("Помогите армии")
			if not pointer.Enabled then
				bad("первый бой: в лес не пошёл, а стрелки к пушке нет")
			end
			do -- волков и кабанов победили, с новым ходом они вернулись: снова в лес, и только потом к пушке
				local set, clean = campMarkers()
				begin(0, 904)
				set(3, false)
				pass(47)
				says("зверей в лесу", "camp1")
				set(1, false)
				set(2, false)
				pass(60)
				local function turn2(name)
					State:__fire({ phase = name, matchId = 904, vsBot = false, gave = 0, votes = 0, turn = 2, side = 1, timeLeft = 30, wave = 1, waves = 4,
						myHp = 1000, myMaxHp = 1000, enemyHp = 1000, enemyMaxHp = 1000, message = "",
						myTowers = { 1, 1, 1 }, enemyTowers = { 1, 1, 1 }, army = { level = 1, power = 1, treasury = 0, nextPrice = 200 } })
				end
				turn2("pause")
				pass(10)
				set(1, true)
				set(2, true)
				turn2("battle")
				pass(6)
				says("зверей в лесу", "camp1")
				pass(20)
				if shown(banner) then
					bad("звери вернулись: к пушке зовут, не дав дойти до леса")
				end
				pass(26)
				says("Помогите армии")
				clean()
			end
			do -- лагерь зачищен: сразу к следующему по силам, потом к голему; не пошёл — полный карман; хватает на уровень — домой
				local set, clean = campMarkers()
				local was, level = localPlayer.Character, localPlayer:GetAttribute("HeroLevel")
				local hero, hrp = Instance.new("Model"), Instance.new("Part")
				hrp.Name, hrp.Parent = "HumanoidRootPart", hero
				local function at(name)
					local x, z = require("Tutorial").place(require("Config"), 1, name)
					hrp.Position = Vector3.new(x, 3, z)
				end
				localPlayer.Character = hero
				localPlayer:SetAttribute("HeroLevel", 1)
				at("camp1")
				begin(0, 905)
				pass(10)
				if shown(banner) then
					bad("первый бой: зовут в следующий лагерь, а первый ещё не зачищен")
				end
				localPlayer:SetAttribute("Pocket", 14)
				set(1, false)
				pass(3)
				if shown(banner) then
					bad("первый бой: зовут в следующий лагерь раньше четырёх секунд")
				end
				pass(2)
				says("бегите к лагерю 2", "camp2")
				pass(26) -- не пошёл
				says("даже если его мало", "treasury")
				at("camp2")
				pass(1)
				if shown(banner) or pointer.Enabled then
					bad("первый бой: герой уже у лагеря, а его всё ещё зовут")
				end
				pass(30)
				if shown(banner) then
					bad("первый бой: герой бьётся в лагере, а его зовут сдавать золото")
				end
				local hum = Instance.new("Humanoid") -- ранен посреди боя: молчим; отошёл — в новый лагерь не зовём, только домой
				hum.MaxHealth, hum.Health, hum.Parent = 100, 20, hero
				begin(0, 907)
				at("camp2")
				localPlayer:SetAttribute("Pocket", 14)
				pass(22)
				if shown(banner) then
					bad("первый бой: раненый герой бьётся в лагере, а его зовут сдавать золото")
				end
				at("camp1")
				pass(1)
				says("даже если его мало", "treasury")
				hum:Destroy()
				pass(12)
				localPlayer:SetAttribute("HeroLevel", 3)
				localPlayer:SetAttribute("Pocket", 30)
				set(2, false)
				pass(5)
				says("бегите к лагерю 3", "camp3")
				set(3, false) -- голема добил напарник, а кабаны живы
				set(2, true)
				at("camp1")
				pass(1)
				says("бегите к лагерю 2", "camp2")
				set(3, true)
				set(2, false)
				pass(1)
				says("бегите к лагерю 3", "camp3")
				pass(27)
				says("В кармане 30")
				localPlayer:SetAttribute("Pocket", 200)
				pass(1)
				says("Хватает на 2 уровень", "treasury")
				localPlayer.Character = was
				localPlayer:SetAttribute("Pocket", 0)
				localPlayer:SetAttribute("HeroLevel", level)
				clean()
			end
			do -- за пушкой позвали сдать полный карман: встал — зовут туда же, а не в лагерь
				local set, clean = campMarkers()
				local was, level = localPlayer.Character, localPlayer:GetAttribute("HeroLevel")
				local hero, hrp = Instance.new("Model"), Instance.new("Part")
				hrp.Name, hrp.Parent = "HumanoidRootPart", hero
				hrp.Position = Vector3.new(0, 3, 0)
				localPlayer.Character = hero
				localPlayer:SetAttribute("HeroLevel", 1)
				local function called(id)
					begin(0, id)
					localPlayer:SetAttribute("Gunner", 1) -- после begin: выход в лобби его снимает
					set(1, true)
					set(2, true)
					pass(1)
					localPlayer:SetAttribute("Pocket", 40)
					pass(40)
					says("В кармане 40")
					localPlayer:SetAttribute("Gunner", nil)
					pass(1)
					says("В кармане 40")
				end
				called(940)
				pass(20)
				says("В кармане 40")
				pass(6) -- домой так и не пошёл
				says("бегите к лагерю")
				called(941)
				local x, z = require("Tutorial").place(require("Config"), 1, "camp1")
				hrp.Position = Vector3.new(x, 3, z)
				pass(1)
				if shown(banner) then
					bad("полный карман: герой бьётся в лагере, а полоса зовёт домой")
				end
				hrp.Position = Vector3.new(0, 3, 0)
				pass(1)
				says("В кармане 40") -- пробегал мимо лагеря
				localPlayer:SetAttribute("Pocket", 55) -- армия снесла башню
				pass(1)
				says("В кармане 55")
				local hum = Instance.new("Humanoid")
				hum.MaxHealth, hum.Health, hum.Parent = 100, 0, hero
				pass(1)
				if shown(banner) or pointer.Enabled then
					bad("полный карман: герой погиб, а его всё ещё зовут домой")
				end
				hum:Destroy()
				pass(1)
				says("В кармане 55")
				hrp.Position = Vector3.new(x, 3, z)
				pass(1)
				localPlayer:SetAttribute("Pocket", 65) -- остался и добыл
				set(1, false)
				pass(5)
				says("бегите к лагерю 2", "camp2")
				localPlayer.Character = was
				localPlayer:SetAttribute("Pocket", 0)
				localPlayer:SetAttribute("HeroLevel", level)
				clean()
			end
			begin(0, 908) -- прогресс не загрузился: копия пустая, а игрок может быть опытным
			RS.ProfileRemotes.Snapshot.OnClientEvent:__fire({ profile = fakeProfile, status = "readonly" })
			pass(60)
			if shown(banner) then
				bad("прогресс не загрузился, а игроку показывают советы новичка")
			end
			do -- побед уже четыре, но Средний победил дважды подряд: советы вернулись
				local lost = fakeProfile.stats.normalLosses
				fakeProfile.stats.normalLosses = require("Config").Bot.easyAfterLosses
				begin(12, 909, 4)
				pass(47)
				says("зверей в лесу", "camp1")
				fakeProfile.stats.normalLosses = lost
			end
			begin(9, 910, 0) -- девять боёв без единой победы
			pass(47)
			says("зверей в лесу", "camp1")
			begin(7, 906, 2)
			pass(47)
			says("зверей в лесу", "camp1") -- семь боёв, но побед всего две
			for _, b in ipairs({ { 3, 3 }, { 8, 1 } }) do
				begin(b[1], nil, b[2])
				pass(60)
				if shown(banner) then
					bad(string.format("боёв %d, побед %d: советы новичка остались", b[1], b[2]))
				end
			end
			lobbyState()
			for n in pairs({ TutorialDone = 1, MatchSide = 1, Pocket = 1, HornOpen = 1, CD_Horn = 1, Depositing = 1 }) do
				localPlayer:SetAttribute(n, keep[n])
			end
			fakeProfile.stats.matches, fakeProfile.stats.byMode = matches, byMode
			RS.ProfileRemotes.Snapshot.OnClientEvent:__fire({ profile = fakeProfile, status = "ok" })
			rs.RenderStepped:__fire(1 / 30)
		end

		-- Подсказки пропущены крестиком: доигранный учебный бой зовёт в круг, брошенный нет; стрелка к порталу погасла
		do
			local rs = game:GetService("RunService")
			local keep = { TutorialDone = localPlayer:GetAttribute("TutorialDone"), IntroFinished = localPlayer:GetAttribute("IntroFinished") }
			local banner, pointer = find("TutorialUI", "TutorialPocketBanner"), localPlayer.PlayerGui:FindFirstChild("TutorialPointer")
			local castle, made = workspace:FindFirstChild("LobbyCastle"), nil
			if not castle then
				made = Instance.new("Model")
				made.Name, made.Parent = "LobbyCastle", workspace
				castle = made
			end
			local veil = Instance.new("Part")
			veil.Name, veil.Position = "PortalVeil", Vector3.new(1500, 20, 0)
			veil:SetAttribute("Portal", "tutorial")
			veil.Parent = castle
			local hum = localPlayer.Character and localPlayer.Character:FindFirstChildOfClass("Humanoid")
			if hum and not hum.MoveDirection then
				hum.MoveDirection = Vector3.zero -- заглушка его не знает
			end
			for _, result in ipairs({ false, "lose" }) do
				standIn(nil)
				lobbyState()
				localPlayer:SetAttribute("TutorialDone", false)
				localPlayer:SetAttribute("IntroFinished", nil)
				localPlayer:SetAttribute("IntroFinished", true) -- минута стрелки к порталу пошла
				rs.RenderStepped:__fire(1 / 30)
				if not pointer.Enabled then
					bad("новичка не ведёт стрелка к учебному порталу")
				end
				localPlayer:SetAttribute("MatchSide", 1)
				local function say(phase, res)
					State:__fire({ phase = phase, matchId = result and 811 or 810, result = res or nil, vsBot = true, lesson = true, gave = 0, votes = 0, camps = 0, turn = 1, side = 1,
						timeLeft = 30, wave = 1, waves = 4, myHp = 1000, myMaxHp = 1000, enemyHp = 1000, enemyMaxHp = 1000, message = "",
						myTowers = { 1, 1, 1 }, enemyTowers = { 1, 1, 1 }, army = { level = 1, power = 1, treasury = 0, nextPrice = 30 } })
				end
				say("battle")
				rs.RenderStepped:__fire(1 / 30)
				for _, d in ipairs(localPlayer.PlayerGui.TutorialUI:GetDescendants()) do
					if d.ClassName == "TextButton" and (d.Text == "Пропустить" or d.Text == "X") then
						d.MouseButton1Click:__fire()
					end
				end
				localPlayer:SetAttribute("TutorialDone", true) -- так отвечает сервер
				-- вышел и вернулся в тот же бой: пропущенный урок молчит
				lobbyState()
				localPlayer:SetAttribute("MatchSide", 1)
				say("battle")
				rs.RenderStepped:__fire(1 / 30)
				rs.RenderStepped:__fire(1 / 30)
				if shown(find("TutorialUI", touch and "TutorialStrip" or "TutorialCard")) then
					bad("урок пропущен, а после возврата в тот же бой начался снова")
				end
				if result then
					say("ended", result)
				end
				lobbyState()
				rs.RenderStepped:__fire(1 / 30)
				rs.RenderStepped:__fire(1 / 30)
				if shown(banner) ~= (result ~= false) then
					bad(result and "учебный бой доигран без подсказок, а в круг не зовут" or "учебный бой брошен, а в круг зовут")
				end
				if not result and pointer.Enabled then
					bad("урок пропущен, а стрелка к порталу горит")
				end
				localPlayer:SetAttribute("MatchSide", 1) -- следующий бой гасит приглашение
				rs.RenderStepped:__fire(1 / 30)
				lobbyState()
			end
			veil:Destroy()
			if made then
				made:Destroy()
			end
			for _, n in ipairs({ "TutorialDone", "IntroFinished" }) do
				localPlayer:SetAttribute(n, keep[n])
			end
			rs.RenderStepped:__fire(1 / 30)
		end

		-- Урок пройден: в лобби полоса зовёт в круг «1 против бота», в круге обведена сложность бота
		do
			local rs = game:GetService("RunService")
			local function frames()
				rs.RenderStepped:__fire(1 / 30)
				rs.RenderStepped:__fire(1 / 30)
			end
			local function lesson(army)
				State:__fire({ phase = "battle", vsBot = true, camps = army.treasury > 0 and 1 or 0, gave = army.treasury, votes = army.choice and 1 or 0, turn = 1, maxTurns = 7, side = 1, timeLeft = 30, wave = 1, waves = 4,
					myHp = 1000, myMaxHp = 1000, enemyHp = 1000, enemyMaxHp = 1000, message = "",
					myTowers = { 1, 1, 1 }, enemyTowers = { 1, 1, 1 }, army = army })
			end
			standIn(nil)
			lobbyState()
			localPlayer:SetAttribute("TutorialDone", false)
			localPlayer:SetAttribute("MatchSide", 1)
			localPlayer:SetAttribute("Pocket", 0)
			localPlayer:SetAttribute("CD_Q", nil)
			lesson({ level = 1, power = 1, treasury = 0, nextPrice = 30 })
			frames()
			for _, d in ipairs(find("TutorialUI", touch and "TutorialStrip" or "TutorialCard"):GetDescendants()) do
				if d.ClassName == "TextButton" and d.Text == (touch and "" or "Понятно") then
					d.MouseButton1Click:__fire()
				end
			end
			localPlayer:SetAttribute("XP", (localPlayer:GetAttribute("XP") or 0) + 5)
			localPlayer:SetAttribute("CD_Q", 1)
			lesson({ level = 1, power = 1, treasury = 14, nextPrice = 30 })
			lesson({ level = 2, power = 1, treasury = 0, nextPrice = 60,
				choice = { level = 2, timeLeft = 10, myVote = 1, options = { { name = "Копейщик" }, { name = "Лучник" } } } })
			frames()
			lobbyState()
			frames()
			local banner, pointer = find("TutorialUI", "TutorialPocketBanner"), localPlayer.PlayerGui:FindFirstChild("TutorialPointer")
			local ring = find("TutorialUI", "TutorialRing")
			if not shown(banner) or not string.find(banner.Text, "1 против бота", 1, true) then
				bad("после урока лобби не зовёт в круг «1 против бота»")
			end
			if not pointer.Enabled or (pointer.Adornee.Position - zoneAt.bot).Magnitude > 6 then
				bad("после урока стрелка не стоит над кругом «1 против бота»")
			end
			if localPlayer:GetAttribute("LessonNext") ~= "go" then
				bad("приглашение в бой не остановило квест замка")
			end
			inside(banner, "приглашение в круг")
			local around = { { banner, "приглашение в круг" } }
			for _, b in ipairs(bottom) do
				table.insert(around, b)
			end
			apart(around)
			standIn("bot")
			local row = find("BattleUI", "Difficulty")
			if find("BattleUI", "Difficulty_easy").BackgroundColor3 ~= find("BattleUI", "SearchButton").BackgroundColor3 then
				bad("после урока выбран не лёгкий бот")
			end
			local dx, dy, dw, dh = rect(row)
			row.AbsolutePosition, row.AbsoluteSize = Vector2.new(dx, dy), Vector2.new(dw, dh) -- заглушка их не считает
			frames()
			if shown(banner) or pointer.Enabled then
				bad("в круге «1 против бота» приглашение не погасло")
			end
			local rx, ry = rect(ring)
			if not shown(ring) or math.abs(rx + 6 - dx) > 1 or math.abs(ry + 6 - dy) > 1 then
				bad("в круге «1 против бота» сложность не обведена")
			end
			battle.Lobby.OnClientEvent:__fire({ status = "queued", mode = "bot", waiting = {}, online = 1 })
			frames()
			standIn(nil)
			lobbyState()
			frames()
			if shown(banner) or shown(ring) or pointer.Enabled then
				bad("игрок уже начал бой, а приглашение вернулось")
			end
			localPlayer:SetAttribute("TutorialDone", true)
			matchState()
		end

		-- выбор умения A/B
		local pick = find("SkillsModal", "Pick")
		pick.Visible = true
		inside(pick, "выбор умения")
		pick.Visible = false

		-- прокачка: шар → подсвеченные способности → окно уточнения (просьба ilias 24.12)
		do
			local names = { "Skill_Q", "Skill_W", "Skill_E", "Cards", "Upgrades", "HeroLevel", "HeroClass", "MatchSide", "ClassOpen", "Gunner", "ArmyChoosing" }
			local keep = {}
			for _, n in ipairs(names) do
				keep[n] = localPlayer:GetAttribute(n)
			end
			localPlayer:SetAttribute("ClassOpen", nil)
			localPlayer:SetAttribute("Gunner", nil)
			localPlayer:SetAttribute("ArmyChoosing", nil)
			local HC = require("Config").HeroClasses
			local XpShow = require("XpShow")
			local busy = XpShow.busy
			XpShow.busy = function()
				return false
			end
			local os0, now0 = os, os.clock() + 100
			os = setmetatable({ clock = function() -- между выборами проходит время: ответ сервера ждут 1,5 с
				return now0
			end }, { __index = os0 })
			local function skip(t)
				now0 += t
				game:GetService("RunService").RenderStepped:__fire(1 / 30)
			end
			local orb, window = find("SkillsUI", "Level"), find("SkillsModal", "Upgrade")
			local function press(b)
				b.Activated:__fire()
			end
			local function part(n)
				return window:FindFirstChild(n)
			end
			local function card(i)
				return part("Card" .. i)
			end
			-- chosen: номер нажатой карточки; nil — ещё не нажата ни одна, «Прокачать» нет
			local function look(where, chosen)
				inside(window, where)
				local list = { { part("Cancel"), "«Отменить»" }, { part("Title"), "заголовок" } }
				finger(part("Cancel"), where .. ": Cancel", 44)
				textFits(part("Title"), where .. " Title")
				for i = 1, 3 do
					local c = card(i)
					if shown(c) then
						local at = where .. " карточка " .. i
						table.insert(list, { c, "карточка " .. i })
						finger(c, at, 90)
						local _, _, sw, sh = rect(c.Sky)
						if sw < 150 or sh < 84 then
							bad(string.format("%s: показ мелкий %d×%d", at, sw, sh))
						end
						local inner = { { c.Sky, at .. ": показ" }, { c.SkillPicture, at .. ": картинка" }, { c.SkillName, at .. ": название" },
							{ c.SkillNote, at .. ": описание" }, { i == chosen and part("Confirm") or c.SkillMeta, at .. ": низ карточки" } }
						local _, sy0, _, sh0 = rect(c.Sky)
						local _, ny0, _, nh0 = rect(c.SkillName)
						if ny0 >= sy0 and ny0 + nh0 <= sy0 + sh0 + 0.5 and shown(c.Sky.Strip) then
							table.remove(inner, 1) -- картинка и название стоят на полосе поверх показа
						end
						apart(inner)
						local cx, cy, cw, ch = rect(c)
						for _, o in ipairs(inner) do
							local x, y, w, h = rect(o[1])
							if x < cx - 0.5 or y < cy - 0.5 or x + w > cx + cw + 0.5 or y + h > cy + ch + 0.5 then
								bad(o[2] .. " вылезает из карточки")
							end
						end
						textFits(c.SkillName, at .. " SkillName")
						textFits(c.SkillNote, at .. " SkillNote")
						if i == chosen then
							finger(part("Confirm"), at .. ": Confirm", 44)
							textFits(part("Confirm"), at .. " Confirm")
						else
							textFits(c.SkillMeta, at .. " SkillMeta")
						end
						if (c:GetAttribute("Selected") == true) ~= (i == chosen) then
							bad(at .. ": подсветка не у той карточки")
						end
					end
				end
				apart(list)
				if shown(part("Confirm")) ~= (chosen ~= nil) then
					bad(where .. ": «Прокачать» " .. (chosen and "не появилась" or "видна до выбора"))
				end
			end
			-- открытое окно: ничего не выбрано, потом нажимаем каждую карточку. Возвращает, сколько карточек
			local function tour(where)
				look(where, not shown(card(2)) and 1 or nil)
				local n = 0
				for i = 1, 3 do
					if shown(card(i)) then
						n += 1
						press(card(i))
						look(where, i)
					end
				end
				return n
			end
			for _, cls in ipairs(HC.order) do
				localPlayer:SetAttribute("MatchSide", nil)
				localPlayer:SetAttribute("HeroClass", cls)
				for _, n in ipairs({ "Skill_Q", "Skill_W", "Skill_E", "Cards", "Upgrades" }) do
					localPlayer:SetAttribute(n, nil)
				end
				localPlayer:SetAttribute("HeroLevel", 1)
				-- учебный бой: окно ждёт шага «Способность»
				localPlayer:SetAttribute("LessonSkill", nil)
				localPlayer:SetAttribute("Lesson", true)
				localPlayer:SetAttribute("MatchSide", 1)
				if shown(window) then
					bad(cls .. ": в учебном бою окно способности открылось до своего шага")
				end
				localPlayer:SetAttribute("LessonSkill", true)
				if not shown(window) then
					bad(cls .. ": на шаге «Способность» окно не открылось")
				end
				localPlayer:SetAttribute("Lesson", nil)
				skip(2)
				if not shown(window) or shown(part("Cancel")) then
					bad(cls .. ": в начале матча окно первой способности не открылось само")
				end
				-- срок способности — свой, а не остаток от выбора класса
				localPlayer:SetAttribute("MatchSide", nil)
				localPlayer:SetAttribute("SkillPickUntil", workspace:GetServerTimeNow() + 9.5) -- не ровно 10: из-за округления дробей выходило и «11 с»
				localPlayer:SetAttribute("MatchSide", 1)
				local timed = false
				for _, d in ipairs(window:GetDescendants()) do
					timed = timed or d.ClassName == "TextLabel" and string.find(d.Text, "осталось 10 с", 1, true) ~= nil
				end
				if not timed then
					bad(cls .. ": в окне первой способности нет её срока")
				end
				localPlayer:SetAttribute("SkillPickUntil", nil)
				if tour(cls .. " Q") ~= 2 then
					bad(cls .. ": первых способностей на выбор не две")
				end
				localPlayer:SetAttribute("Skill_Q", "A")
				if shown(window) then
					bad(cls .. ": первая способность выбрана, а окно не закрылось")
				end
				-- 5 уровень: ждут вторая и пассивная, окно само не открывается
				localPlayer:SetAttribute("HeroLevel", 5)
				skip(2)
				if shown(find("SkillsUI", "Up_W")) then
					bad(cls .. ": новый уровень сам зажёг способности")
				end
				if not find("SkillsUI", "Level"):GetAttribute("Ready") then
					bad(cls .. ": есть что прокачать, а круг уровня об этом не говорит")
				end
				if shown(window) then
					bad(cls .. ": новый уровень открыл окно сам")
				end
				local lit = find("SkillsUI", "Up_W")
				local passive = touch and find("SkillsUI", "UpHero1") or find("SkillsUI", "Up_E")
				if shown(lit) then
					bad("способности светятся до нажатия на шар")
				end
				press(orb)
				skip(0.1)
				if not shown(lit) or not shown(passive) or shown(find("SkillsUI", "Up_Q")) then
					bad(cls .. ": после нажатия на шар светится не то")
				end
				finger(lit, "светящаяся способность", 44)
				finger(passive, "светящаяся пассивная", 44)
				inside(passive, "светящаяся пассивная")
				for _, b in ipairs({ lit, passive }) do
					press(b)
					if not shown(window) or not shown(part("Cancel")) then
						bad(cls .. ": нажатие на светящуюся способность не открыло окно")
					end
					if tour(cls .. " " .. b.Name) ~= 3 then
						bad(cls .. ": видны не все три способности сразу")
					end
					press(part("Cancel"))
					if shown(window) or not shown(lit) then
						bad(cls .. ": «Отменить» не вернуло к подсвеченным способностям")
					end
				end
				-- новый ход сворачивает окно в шар, выбор не теряется
				press(lit)
				local turn0 = workspace:GetAttribute("BattleTurn")
				workspace:SetAttribute("BattleTurn", (turn0 or 1) + 1)
				if shown(window) or shown(lit) then
					bad(cls .. ": новый ход не свернул окно прокачки")
				end
				workspace:SetAttribute("BattleTurn", turn0)
				press(orb)
				press(lit)
				if not shown(window) then
					bad(cls .. ": после сворачивания выбор пропал")
				end
				-- итог матча: ни окна, ни подсветки, шар не зовёт
				workspace:SetAttribute("MatchOver", true)
				press(orb)
				if shown(window) or shown(lit) then
					bad(cls .. ": окно прокачки осталось поверх празднования")
				end
				workspace:SetAttribute("MatchOver", nil)
				localPlayer:SetAttribute("Skill_W", "A")
				localPlayer:SetAttribute("Skill_E", "A")
				skip(2)
				if shown(lit) or shown(passive) then
					bad(cls .. ": всё выбрано, а способности светятся")
				end
				-- три усиления: способности и самого героя; у карточек героя свои кружки над шаром
				local hero = {}
				for _, c in ipairs(require("Config").HeroUpgrades.cards) do
					if c.class == cls and not c.needs then
						table.insert(hero, c.id)
					end
				end
				for _, cards in ipairs({ { "powerQ", "cdQ", "chargeQ" }, { hero[1], hero[2], hero[3] }, { "powerW", hero[1], "cdQ" } }) do
					localPlayer:SetAttribute("Cards", table.concat(cards, ","))
					skip(1)
					press(orb)
					skip(0.1)
					local seen, list = 0, { { orb, "шар уровня" }, { find("SkillsUI", "Health"), "здоровье" } }
					for _, n in ipairs({ "Slot_Q", "Slot_W", "Slot_R", "Slot_E" }) do
						table.insert(list, { find("SkillsUI", n), n })
					end
					for _, n in ipairs({ "Up_Q", "Up_W", "UpHero1", "UpHero2", "UpHero3" }) do
						local b = find("SkillsUI", n)
						if string.sub(n, 1, 6) == "UpHero" then
							table.insert(list, { b, n })
							inside(b, n)
							if touch and shown(b) and rect(b) < W * 0.4 then
								bad(cls .. ": " .. n .. " в зоне джойстика")
							end
						end
						if shown(b) then
							finger(b, n, 44)
							press(b)
							seen += tour(cls .. " усиление " .. n)
							press(part("Cancel"))
						end
					end
					apart(list)
					if seen ~= 3 then
						bad(cls .. ": из трёх усилений можно открыть " .. seen)
					end
					-- подтверждение: окно закрыто, шар до ответа сервера спокоен
					for _, n in ipairs({ "Up_Q", "Up_W", "UpHero1" }) do
						if shown(find("SkillsUI", n)) then
							press(find("SkillsUI", n))
							break
						end
					end
					press(card(1))
					press(part("Confirm")) -- второе нажатие подряд: ещё не подтверждает
					if not shown(window) then
						bad(cls .. ": двойное нажатие сразу прокачало способность")
					end
					skip(0.5)
					press(part("Confirm"))
					if shown(window) or shown(find("SkillsUI", "Up_Q")) or shown(find("SkillsUI", "UpHero1")) then
						bad(cls .. ": после «Прокачать» окно или подсветка остались")
					end
					-- сервер ответил, и накоплено ещё одно усиление: способности загораются сразу
					localPlayer:SetAttribute("Cards", "powerQ")
					localPlayer:SetAttribute("Upgrades", cards[1])
					skip(0.1)
					if not shown(find("SkillsUI", "Up_Q")) then
						bad(cls .. ": следующее накопленное усиление не загорелось")
					end
					press(orb)
					localPlayer:SetAttribute("Cards", nil)
					skip(2)
				end
			end
			-- ролик не загрузился из-за сети: на карточке картинка, через несколько секунд загрузка повторяется
			do
				local CP = game:GetService("ContentProvider")
				local load0, tries, works = CP.PreloadAsync, 0, false
				CP.PreloadAsync = function(_, list, cb)
					tries += 1
					for _, image in ipairs(list) do
						if type(image) == "string" then
							bad("ролик просят строкой: движок на это отвечает неудачей")
						end
						cb(type(image) == "string" and image or image.Image, works and Enum.AssetFetchStatus.Success or Enum.AssetFetchStatus.Failure)
					end
				end
				local film = require("SkillFilm").new(Instance.new("Folder"), {})
				local id = "strike.retry" .. now0 .. "_" .. math.random(1e9) -- загруженное помнит модуль, он один на все размеры
				local Films = require("SkillFilms").films
				Films[id] = { n = 30, ids = { 1, 2 } }
				local function visible()
					return film.view.Page1.ImageTransparency == 0
				end
				film.set(id)
				film.step(now0)
				if tries ~= 1 or visible() then
					bad("ролик без сети: показан пустой лист или запросы идут каждый кадр (" .. tries .. ")")
				end
				works = true
				now0 += 5
				film.step(now0)
				film.step(now0)
				if tries ~= 2 or not visible() then
					bad("ролик не загрузился со второй попытки")
				end
				-- загрузка каждый раз сообщает о неудаче: со второй попытки ролик всё равно идёт
				works, tries = false, 0
				local stuck = id .. "x"
				Films[stuck] = Films[id]
				film.set(stuck)
				now0 += 5
				film.step(now0)
				film.step(now0)
				if tries ~= 2 or not visible() then
					bad("ролик не показан, хотя картинки могли прийти (" .. tries .. ")")
				end
				Films[id], Films[stuck], CP.PreloadAsync = nil, nil, load0
			end
			os, XpShow.busy = os0, busy
			for _, n in ipairs(names) do
				localPlayer:SetAttribute(n, keep[n])
			end
			matchState()
		end

		-- Лавка гоблина со всеми товарами
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "GoblinShop"
		prompt:SetAttribute("Side", 1)
		local shop = find("ShopUI", "Shop")
		if not shop.Visible then
			game:GetService("ProximityPromptService").PromptTriggered:__fire(prompt, localPlayer)
		end
		assert(shop.Visible, "лавка не открылась")
		inside(shop, "лавка")
		-- кнопки боя под лавкой, а выбор армии, у которого идёт срок, над ней
		do
			local was = localPlayer:GetAttribute("ArmyChoosing")
			for _, choosing in ipairs({ true, false }) do
				localPlayer:SetAttribute("ArmyChoosing", choosing or nil)
				for _, name in ipairs({ "SkillsUI", "HornUI", "BattleMap", "BattleUI" }) do
					local under = (pg[name].DisplayOrder or 0) < pg.ShopUI.DisplayOrder
					if not choosing and not under then
						bad("кнопки боя (" .. name .. ") лежат поверх лавки")
					elseif choosing and name ~= "BattleMap" and under ~= (name ~= "BattleUI") then
						bad("выбор армии открыт: слой " .. name .. " и лавка перепутаны")
					end
				end
			end
			localPlayer:SetAttribute("ArmyChoosing", was)
		end
		-- окно первой способности не открывается под лавкой, а ждёт её закрытия (отчёт dot 297)
		do
			local keep = {}
			for _, n in ipairs({ "ArmyChoosing", "Cards", "Skill_Q", "Skill_W", "Skill_E" }) do
				keep[n] = localPlayer:GetAttribute(n)
				localPlayer:SetAttribute(n, nil)
			end
			local pick = find("SkillsModal", "Upgrade")
			if shown(pick) then
				bad("окно первой способности открылось под лавкой")
			end
			find("ShopUI", "Close").MouseButton1Click:__fire()
			if not shown(pick) then
				bad("лавку закрыли, а окно первой способности не открылось")
			end
			game:GetService("ProximityPromptService").PromptTriggered:__fire(prompt, localPlayer)
			if shown(shop) then
				bad("лавка открылась поверх выбора способности")
			end
			for n, v in pairs(keep) do
				localPlayer:SetAttribute(n, v)
			end
			-- итог матча решён: лавка поверх празднования не открывается
			local army = localPlayer:GetAttribute("ArmyChoosing")
			workspace:SetAttribute("MatchOver", true)
			game:GetService("ProximityPromptService").PromptTriggered:__fire(prompt, localPlayer)
			if shown(shop) then
				bad("лавка открылась поверх празднования")
			end
			localPlayer:SetAttribute("ArmyChoosing", true) -- чтобы окно способности не заняло место лавки
			workspace:SetAttribute("MatchOver", nil)
			game:GetService("ProximityPromptService").PromptTriggered:__fire(prompt, localPlayer)
			localPlayer:SetAttribute("ArmyChoosing", army)
		end
		inside(find("ShopUI", "Close"), "закрытие лавки")
		finger(find("ShopUI", "Close"), "закрытие лавки", 44)
		for _, d in ipairs(shop:GetDescendants()) do
			if d.Name == "Note" and shown(d) then
				textFits(d, "лавка гоблина в бою")
			end
		end
		-- купленный предмет: в его строке кнопка «Продать» под палец
		do
			local Cfg = require("Config")
			local cls = localPlayer:GetAttribute("HeroClass") or Cfg.HeroClasses.order[1]
			local first
			for _, it in ipairs(Cfg.Goblin.items) do
				if it.class == cls and not first then
					first = it
				end
			end
			localPlayer:SetAttribute("Item_" .. first.id, true)
			local sellShown = nil
			for _, d in ipairs(shop:GetDescendants()) do
				if d.Name == "Sell" and shown(d) then
					sellShown = d
				end
			end
			assert(sellShown ~= nil, "у купленного предмета нет кнопки «Продать»")
			-- на экране кнопка может быть ниже края списка: до неё доходят прокруткой, поэтому проверяем только размер
			finger(sellShown, "кнопка «Продать»", 44)
			localPlayer:SetAttribute("Item_" .. first.id, nil)
		end
		-- порядок: доступное сверху; покупает только кнопка с ценой; строки не прыгают; каждый раз с начала списка
		do
			local Cfg = require("Config")
			local list, sent = find("ShopUI", "List"), {}
			local shopEvent = RS.HeroRemotes.Shop
			local keepFire, was = rawget(shopEvent, "FireServer"), localPlayer:GetAttribute("Shards")
			rawset(shopEvent, "FireServer", function(_, id)
				table.insert(sent, id)
			end)
			local function reopen(shards)
				find("ShopUI", "Close").MouseButton1Click:__fire()
				localPlayer:SetAttribute("Shards", shards)
				list.CanvasPosition = Vector2.new(0, 120)
				game:GetService("ProximityPromptService").PromptTriggered:__fire(prompt, localPlayer)
			end
			local function order()
				local ids, at = {}, {}
				for _, d in ipairs(list:GetChildren()) do
					if string.sub(d.Name, 1, 4) == "Row_" and shown(d) then
						local id = string.sub(d.Name, 5)
						table.insert(ids, id)
						at[id] = d.Position.Y.Offset
					end
				end
				table.sort(ids, function(a, b)
					return at[a] < at[b]
				end)
				return ids
			end
			local price = {}
			for _, it in ipairs(Cfg.Goblin.items) do
				price[it.id] = it.price
			end
			for _, shards in ipairs({ 0, 5, 8, 12, 99 }) do
				reopen(shards)
				local ids, poor = order(), false
				if list.CanvasPosition.Y ~= 0 then
					bad("лавка открылась не с начала списка")
				end
				for _, id in ipairs(ids) do
					if price[id] > shards then
						poor = true
					elseif poor then
						bad("лавка: доступное «" .. id .. "» ниже недоступного, реликвий " .. shards)
					end
				end
				for _, id in ipairs(ids) do
					local row = list:FindFirstChild("Row_" .. id)
					if row.ClassName ~= "Frame" then
						bad("лавка: покупает вся строка «" .. id .. "»")
					end
					finger(row.Buy, "лавка, купить " .. id, 44)
					finger(row.Wish, "лавка, в список " .. id, 44)
					for line in string.gmatch(row.Buy.Text, "[^\n]+") do
						if utf8.len(line) * row.Buy.TextSize * 0.62 > 92 then
							bad("лавка: не влезает «" .. line .. "»")
						end
					end
				end
				-- купил зелье: реликвий меньше, но строки на месте
				localPlayer:SetAttribute("Shards", math.max(0, shards - 1))
				if table.concat(order(), " ") ~= table.concat(ids, " ") then
					bad("лавка: строки прыгнули после покупки")
				end
			end
			localPlayer:SetAttribute("Potions", 0)
			reopen(99)
			list.Row_potion.Buy.MouseButton1Click:__fire()
			if sent[#sent] ~= "potion" then
				bad("лавка: кнопка с ценой не покупает")
			end
			localPlayer:SetAttribute("Potions", 2)
			if not shown(list.Row_potion.Buy) or list.Row_potion.Buy.Text ~= "Полно" then
				bad("лавка: при двух зельях на кнопке не «Полно»")
			end
			localPlayer:SetAttribute("Potions", 0)
			-- кнопка из двух частей: цена покупает, значок списка отмечает
			local thing
			for _, it in ipairs(Cfg.Goblin.items) do
				thing = thing or it.class == (localPlayer:GetAttribute("HeroClass") or Cfg.HeroClasses.order[1]) and it or nil
			end
			local row = list["Row_" .. thing.id]
			reopen(0)
			local n = #sent
			row.Buy.MouseButton1Click:__fire()
			if #sent ~= n then
				bad("лавка: без реликвий цена что-то отправила: " .. sent[#sent])
			end
			row.Wish.MouseButton1Click:__fire()
			if sent[#sent] ~= "wish:" .. thing.id then
				bad("лавка: значок списка не отмечает предмет")
			end
			localPlayer:SetAttribute("Wish", thing.id)
			if shown(find("ShopRow", "ShopWord")) and find("ShopRow", "ShopWord").Text ~= "0 / " .. thing.price then
				bad("кнопка магазина не показывает, сколько накоплено: " .. find("ShopRow", "ShopWord").Text)
			end
			localPlayer:SetAttribute("Wish", nil)
			local gunner = localPlayer:GetAttribute("Gunner")
			localPlayer:SetAttribute("Gunner", nil) -- у пушки на телефоне вещей внизу нет: там её подсказка
			localPlayer:SetAttribute("Stash", thing.id)
			local slot
			for i = 1, Cfg.Goblin.maxItems do
				local p = find("ShopRow", "Slot" .. i).ItemPicture
				slot = slot or p.Visible and p.ImageTransparency > 0.2 and find("ShopRow", "Slot" .. i) or nil
			end
			if not slot or not shown(slot) then
				bad("вещь, которая ждёт на базе, не видна серой")
			else
				inside(slot, "серая вещь")
				for _, p in ipairs(hud or {}) do
					if p[1].Parent ~= slot.Parent and shown(p[1]) then
						apart({ { slot, "серая вещь" }, p })
					end
				end
			end
			if not string.find(row.Buy.Text, "базе") then
				bad("лавка: у купленного вдали не написано, что оно на базе: " .. row.Buy.Text)
			end
			localPlayer:SetAttribute("Stash", "potion")
			if not string.find(list.Row_potion.Note.Text, "ждёт на базе") then
				bad("лавка: у зелья, купленного вдали, не написано, что оно на базе")
			end
			-- все вещи сразу: ряд целиком на экране и ничего не задевает
			local all = {}
			for _, it in ipairs(Cfg.Goblin.items) do
				if not it.stack and #all < Cfg.Goblin.maxItems then
					table.insert(all, it.id)
				end
			end
			localPlayer:SetAttribute("Stash", table.concat(all, ","))
			for i = 1, #all do
				local s = find("ShopRow", "Slot" .. i)
				inside(s, "вещь " .. i .. " из " .. #all)
				if compact and (s:IsA("GuiButton") or s.Active == true or shown(s.Open)) then
					bad("вещь на телефоне ловит палец вместо джойстика")
				elseif not compact and not shown(s.Open) then
					bad("место вещи не открывает лавку")
				end
				for _, p in ipairs(hud or {}) do
					if p[1].Parent ~= s.Parent and shown(p[1]) then
						apart({ { s, "вещь " .. i }, p })
					end
				end
				if compact and shown(find("BattleUI", "ArmyNeed")) then
					apart({ { s, "вещь " .. i }, { find("BattleUI", "ArmyNeed"), "казна у круга армии" }, { find("SkillsUI", "Level"), "уровень героя" } })
				end
			end
			-- все места заняты, а в списке ещё вещь: отметку можно снять (отчёт dot 401). Бывает, только если мест меньше, чем вещей класса
			local extra
			for _, it in ipairs(Cfg.Goblin.items) do
				if not it.stack and not table.find(all, it.id) and it.class == thing.class then
					extra = it
				end
			end
			if extra then
				localPlayer:SetAttribute("Wish", extra.id)
				reopen(0)
				local r = list["Row_" .. extra.id]
				r.Wish.MouseButton1Click:__fire()
				if not shown(r.Wish) or sent[#sent] ~= "wish:" .. extra.id then
					bad("лавка: мест нет, и отметку не снять")
				end
				apart({ { r.Wish, "значок списка" }, { r.Buy, "«Мест нет»" } })
				localPlayer:SetAttribute("Wish", nil)
			end
			localPlayer:SetAttribute("Gunner", gunner)
			localPlayer:SetAttribute("Stash", nil)
			rawset(shopEvent, "FireServer", keepFire)
			reopen(was)
		end
		local list = find("ShopUI", "List")
		local _, _, _, listH, listScale = rect(list)
		local canvas = list.CanvasSize.Y.Offset * listScale
		print(string.format("-- %d×%d%s: лавка %d×%d, видно списка %d из %d (остальное прокруткой)", W, H, compact and " телефон" or "",
			select(3, rect(shop)), select(4, rect(shop)), listH, canvas))
		find("ShopUI", "Close").MouseButton1Click:__fire()
	end

	-- Телефон, у которого есть мышь и клавиатура (так его видит эмуляция в Studio, так бывает у планшета
	-- с клавиатурой): раскладка всё равно телефонная, а дальше идёт за последним способом ввода
	local function skillsLikePhone()
		local qx, qy = rect(find("SkillsUI", "Slot_Q"))
		local wx, wy = rect(find("SkillsUI", "Slot_W"))
		return qy > wy + 10 -- колесо у «Удара» (Q ниже W), а не ряд по центру
	end
	setScreen(640, 300, true)
	UIS.MouseEnabled, UIS.KeyboardEnabled = true, true
	W, H = 640, 300
	matchState()
	local UiFitMode = require("UiFit")
	if not UiFitMode.isTouch() or not skillsLikePhone() then
		table.insert(problems, "телефон с мышью и клавиатурой: раскладка не телефонная")
	end
	UIS.LastInputTypeChanged:__fire(Enum.UserInputType.MouseMovement)
	if not UiFitMode.isTouch() then
		table.insert(problems, "телефон: движение «мыши» от эмулятора переключило на компьютер")
	end
	-- карточки классов: «Клавиша Q» или «Первая способность» — по тому, чем играют сейчас, а не при запуске
	local function classCards(word)
		local n = 0
		for _, d in ipairs(find("ClassPicker", "ClassWindow"):GetDescendants()) do
			if d:IsA("TextLabel") and string.find(d.Text, word, 1, true) then
				n += 1
			end
		end
		return n
	end
	local cards = classCards("Первая способность")
	if cards == 0 or classCards("Клавиша") > 0 then
		table.insert(problems, "карточки классов на телефоне называют клавиши")
	end
	UIS.LastInputTypeChanged:__fire(Enum.UserInputType.Keyboard)
	if classCards("Клавиша Q") ~= cards or classCards("Первая способность") > 0 then
		table.insert(problems, "карточки классов не перешли на клавиши вслед за вводом")
	end
	if UiFitMode.isTouch() or skillsLikePhone() then
		table.insert(problems, "нажали клавишу: раскладка не переключилась на компьютерную")
	end
	if find("SkillsUI", "Slot_Q"):FindFirstChildOfClass("TextLabel").Text ~= "Q" then
		table.insert(problems, "раскладка компьютера: на кнопке умения нет клавиши Q")
	end
	UIS.LastInputTypeChanged:__fire(Enum.UserInputType.Touch)
	if not UiFitMode.isTouch() or not skillsLikePhone() then
		table.insert(problems, "коснулись пальцем: раскладка не вернулась к телефонной")
	end
	if classCards("Первая способность") ~= cards or classCards("Клавиша") > 0 then
		table.insert(problems, "карточки классов не вернулись к способностям после касания")
	end
	if find("SkillsUI", "Slot_Q"):FindFirstChildOfClass("TextLabel").Text ~= "" then
		table.insert(problems, "телефон: на кнопке умения осталась клавиша")
	end
	UIS.MouseEnabled, UIS.KeyboardEnabled = false, false

	-- Палец автоатаки («Удар» зажат и водит камеру) не нажимает другие кнопки, по которым проезжает,
	-- и ещё полсекунды после отпускания (кнопка срабатывает при отпускании); другие пальцы — нажимают
	local finger, other = { Name = "палец «Удара»" }, { Name = "другой палец" }
	UiFitMode.startGesture(finger)
	if not UiFitMode.isGestureInput(finger) or UiFitMode.isGestureInput(other) or not UiFitMode.isGestureInput(nil) then
		table.insert(problems, "жест «Удара»: не отличается палец автоатаки от других")
	end
	UiFitMode.endGesture(finger)
	if not UiFitMode.isGestureInput(finger) or UiFitMode.isGestureInput(nil) then
		table.insert(problems, "жест «Удара»: отпущенный палец сразу нажимает кнопку под собой")
	end

	for _, p in ipairs(problems) do
		print("-- НЕ ТАК: " .. p)
	end
	print(string.format("-- окна на %d размерах экрана: замечаний %d", #sizes, #problems))
	assert(#problems == 0, "окна не помещаются или налезают друг на друга")
end

-- Вход, приглашения и частота запросов в своём замке: настоящий серверный модуль HomeBase, замок и профили подставные
if SCENARIO == "homeguard" then
	local clock = 1000
	os = setmetatable({ clock = function() return clock end }, { __index = os })
	local sleeping = {}
	local function resume(co, ...)
		local ok, wait = coroutine.resume(co, ...)
		assert(ok, wait)
		if coroutine.status(co) ~= "dead" then
			table.insert(sleeping, { co = co, t = clock + (wait or 0.03) })
		end
	end
	task.wait = function(t) return coroutine.yield(t) end
	task.spawn = function(f, ...) resume(coroutine.create(f), ...) end
	local function pass(seconds)
		local stop = clock + seconds
		while true do
			local best
			for i, s in ipairs(sleeping) do
				if s.t <= stop and (not best or s.t < sleeping[best].t) then
					best = i
				end
			end
			if not best then
				break
			end
			local s = table.remove(sleeping, best)
			clock = math.max(clock, s.t)
			resume(s.co)
		end
		clock = stop
	end

	local failed, total = 0, 0
	local function check(ok, text)
		total += 1
		if not ok then
			failed += 1
			print("-- НЕ ТАК: " .. text)
		end
	end

	-- подставные соседи модуля
	local built, buildFails = 0, false
	-- у Королевства проверочная локация (настоящий Homes), у остальных база по-старому
	for _, race in ipairs({ "Midnight", "Temple", "Pirates" }) do
		__CACHE[race .. "Home"], __CACHE[race .. "Land"] = false, false
	end
	__CACHE.KingdomHome = {
		radius = 120, reach = 128, bottom = -8, top = 24,
		spawn = { x = 0, z = -20, yaw = 180 }, exit = { x = 0, z = -40, yaw = 0 }, trials = { x = 40, z = 0, yaw = 90 },
		sign = { x = 0, y = 30, z = 0 }, border = { { -100, -100 }, { 100, -100 }, { 100, 100 }, { -100, 100 } },
		dummies = { { 10, 10 } }, targets = {}, siege = {}, nodes = { { 0, 0 }, { 5, 5 } }, edges = { { 1, 2 } }, homes = {},
		guards = { { x = 3, z = 3, yaw = 0 } }, village = 2,
		arrive = { x = 60, z = -60, yaw = 180 }, sawmill = { x = 70, z = 0, yaw = 90 }, quarry = { x = -70, z = 0, yaw = -90 },
		plots = { { id = "mill", name = "Мельница", price = 150, x = 50, z = 50, yaw = 0, w = 20, d = 20 } },
	}
	local plotFails = false
	local landFails = false
	__CACHE.KingdomLand = {
		build = function()
			if landFails then
				error("проверка сбоя локации")
			end
		end,
		building = function(_, _, frame, parent)
			if plotFails then
				error("проверка сбоя здания")
			end
			local p = Instance.new("Part")
			p.Name = "Mill"
			p.CFrame = frame
			p.Parent = parent
		end,
		house = function(_, i, parent)
			local p = Instance.new("Part")
			p.Name = "Hut" .. i
			p.Parent = parent
		end,
	}
	__CACHE.Homes, __CACHE.HomeWorlds = nil, nil -- загружены раньше, с настоящими описаниями рас
	__CACHE.Visuals = {
		worldBuilt = true,
		Homes = require("Homes"),
		buildHomeGround = function() return function() end end,
		buildHomeCastle = function()
			if buildFails then
				error("проверка сбоя")
			end
			built += 1
		end,
		buildResident = function() return nil, nil end,
	}
	local profiles, profileChanged, profileReloaded, profileStatus = {}, nil, nil, "ok"
	__CACHE.Profiles = {
		get = function(p) return profiles[p] end,
		update = function(p, f) return f(profiles[p]) end,
		status = function() return profileStatus end,
		onLoaded = function() end,
		onReloaded = function(f) profileReloaded = f end,
		onChanged = function(f) profileChanged = f end,
	}
	local streaming = 0 -- сколько секунд «подгружается мир» перед переносом
	__CACHE.Heroes = {
		teleport = function(p, cf, stillValid)
			p:SetAttribute("Teleporting", true)
			if streaming > 0 then
				task.wait(streaming)
			end
			p:SetAttribute("Teleporting", nil)
			if not stillValid or stillValid() then
				p.Character.PrimaryPart.CFrame = cf
			end
		end,
		notify = function() end,
	}
	__CACHE.Cosmetics = { homeBanner = function() end }

	local PlayersService = game:GetService("Players")
	local list = {}
	rawset(PlayersService, "__players", list)
	rawset(PlayersService, "GetPlayerByUserId", function(_, id)
		for _, p in ipairs(list) do
			if p.UserId == id then
				return p
			end
		end
		return nil
	end)
	local function newPlayer(name, id)
		local p = Instance.new("Player")
		p.Name, p.DisplayName, p.UserId = name, name, id
		rawset(p, "IsFriendsWith", function() return false end)
		local ch = Instance.new("Model")
		local root = Instance.new("Part")
		root.CFrame = CFrame.new(0, 0, 0)
		root.Parent = ch
		ch.PrimaryPart = root
		ch.Parent = workspace
		p.Character = ch
		p.Parent = PlayersService
		profiles[p] = { base = { race = "Kingdom", residents = {}, built = {}, visitors = "friends",
			quests = { Kingdom = "done", Midnight = "done", Temple = "done", Pirates = "done" }, owned = { Midnight = true, Temple = true, Pirates = true }, castles = {}, finished = {}, exchange = { day = 0, seals = 0 } },
			currencies = { seals = 0 }, shop = { owned = {}, storage = 1 } }
		table.insert(list, p)
		return p
	end
	local A, B = newPlayer("Аня", 1), newPlayer("Боря", 2)
	local crowd = {}
	for i = 3, 7 do
		table.insert(crowd, newPlayer("Гость" .. i, i))
	end
	local lobby = Instance.new("SpawnLocation")
	lobby.Name = "LobbySpawn"
	lobby.CFrame = CFrame.new(0, 0, 0)
	lobby.Parent = workspace

	local Home = require("HomeBase")
	local Rules = require("HomeBaseRules")
	local Request = game:GetService("ReplicatedStorage"):FindFirstChild("HomeBaseRemotes").Request
	-- запрос клиента в отдельном потоке, как в Roblox
	local function ask(p, action, arg)
		task.spawn(function()
			Request.OnServerEvent:__fire(p, action, arg)
		end)
	end
	local function send(p, action, arg)
		pass(0.6)
		ask(p, action, arg)
		pass(0.3)
	end
	local function count(p, kind)
		local n = 0
		for _, f in ipairs(__FIRED) do
			if f.remote == "Request" and f.player == p and (kind == nil or (f.data.popup and f.data.popup.kind == kind)) then
				n += 1
			end
		end
		return n
	end
	local function raceIn(p) return profiles[p].base.race end
	local function baseOf(p) return workspace:FindFirstChild("HomeBases"):FindFirstChild("HomeBase_" .. p.UserId) end

	-- hello: первый ответ есть, поток не проходит, кнопка сразу после него работает
	ask(A, "hello")
	check(count(A) == 1, "первый hello получает ответ")
	for _ = 1, 50 do
		ask(A, "hello")
	end
	check(count(A) == 1, "повторы hello остаются без ответа")

	-- отказ во входе не меняет расу и ничего не строит
	A:SetAttribute("MatchSide", 1)
	send(A, "enter", "Pirates")
	check(raceIn(A) == "Kingdom" and built == 0, "вход из матча не меняет расу")
	A:SetAttribute("MatchSide", nil)
	A:SetAttribute("InTrials", true)
	send(A, "enter", "Pirates")
	check(raceIn(A) == "Kingdom" and not Home.isInside(A), "вход из Коридора закрыт")
	A:SetAttribute("InTrials", nil)

	-- обычный вход с выбором расы; перестройка не чаще раза в 4 секунды и через enter, и через setRace
	send(A, "enter", "Pirates")
	check(Home.isInside(A) and raceIn(A) == "Pirates" and built == 1, "вход с выбором расы")
	send(A, "enter", "Temple")
	send(A, "setRace", "Midnight")
	check(raceIn(A) == "Pirates" and built == 1, "частая смена расы не перестраивает замок")
	pass(4)
	send(A, "enter", "Temple")
	check(raceIn(A) == "Temple" and built == 2 and Home.isInside(A), "после паузы раса меняется")

	-- закрытую базу не поставить ни входом, ни кнопкой; стоявшая остаётся
	profiles[A].base.owned.Midnight = nil
	pass(5)
	send(A, "enter", "Midnight")
	send(A, "setRace", "Midnight")
	check(raceIn(A) == "Temple" and built == 2, "закрытая база не ставится")
	profiles[A].base.owned.Midnight = true

	-- мусор вместо номера игрока
	for _, junk in ipairs({ "1", {}, true, 0 / 0, 999 }) do
		send(B, "visit", junk)
	end
	send(B, "visit", nil)
	check(not Home.isInside(B) and baseOf(B) == nil, "мусорная цель никуда не переносит")

	-- приглашение: не тратится при отказе и при сбое постройки, тратится при входе
	send(A, "leave")
	pass(62)
	check(baseOf(A) == nil, "пустой замок убирается через минуту")
	send(A, "invite", 2)
	check(count(B, "invite") == 1, "приглашение пришло")
	send(A, "invite", 2)
	check(count(B, "invite") == 1, "повтор приглашения рано")
	B:SetAttribute("InTrials", true)
	send(B, "visit", 1)
	B:SetAttribute("InTrials", nil)
	buildFails = true
	send(B, "visit", 1)
	check(not Home.isInside(B) and baseOf(A) == nil, "сбой постройки: гость не перенесён, обломков нет")
	buildFails = false
	send(B, "visit", 1)
	check(Home.isInside(B) and baseOf(A) ~= nil, "после сбоя приглашение ещё действует")
	send(B, "leave")
	send(B, "visit", 1)
	check(not Home.isInside(B) and count(A, "knock") == 1, "второй раз по тому же приглашению не войти")
	send(A, "letIn", 2)
	check(Home.isInside(B), "хозяин впустил постучавшего")

	-- матч забрал гостя во время подгрузки мира: приглашение не потрачено
	send(B, "leave")
	pass(11)
	send(A, "invite", 2)
	streaming = 3
	send(B, "visit", 1)
	pass(1)
	B:SetAttribute("MatchSide", 2)
	pass(4)
	B:SetAttribute("MatchSide", nil)
	streaming = 0
	check(not Home.isInside(B), "матч прервал перенос в гости")
	send(B, "visit", 1)
	check(Home.isInside(B), "приглашение после прерванного переноса ещё действует")

	-- гость погиб во время подгрузки мира: он остался в лобби, приглашение цело, хозяину не сказали, что гость зашёл
	send(B, "leave")
	pass(11)
	send(A, "invite", 2)
	local body = B.Character:FindFirstChildOfClass("Humanoid")
	if not body then
		body = Instance.new("Humanoid")
		body.Parent = B.Character
	end
	body.Health = 100
	local arrivals = count(B, "arrived")
	streaming = 3
	send(B, "visit", 1)
	pass(1)
	body.Health = 0
	pass(4)
	streaming = 0
	check(count(B, "arrived") == arrivals, "погибший гость не считается вошедшим")
	body.Health = 100
	send(B, "leave")
	send(B, "visit", 1)
	check(Home.isInside(B) and count(B, "arrived") == arrivals + 1, "приглашение погибшего гостя ещё действует")
	send(B, "leave")
	send(B, "visit", 1)
	check(not Home.isInside(B), "после удавшегося входа приглашение потрачено")

	-- с Арены гость возвращается туда, где гостил: позванный без новой просьбы, непрошеный остаётся в лобби
	pass(11)
	send(A, "invite", 2)
	send(B, "visit", 1)
	send(B, "leave")
	local asked = count(A, "knock")
	B:SetAttribute("HomeBaseReturn", 1)
	task.spawn(Home.back, B)
	pass(5)
	check(Home.isInside(B) and baseOf(A) ~= nil and baseOf(B) == nil and count(A, "knock") == asked,
		"с Арены гость вернулся в замок хозяина")
	check(B:GetAttribute("HomeBaseReturn") == nil, "метка возврата одноразовая")
	send(B, "leave")
	B:SetAttribute("HomeBaseReturn", 99)
	check(Home.back(B) == false and not Home.isInside(B) and count(A, "knock") == asked, "хозяин ушёл из игры: гость в лобби")

	-- хозяин закрыл замок, пока позванный гость был на Арене: старое приглашение не действует, новое действует
	pass(11)
	send(A, "invite", 2)
	send(B, "visit", 1)
	check(Home.isInside(B), "позванный гость вошёл")
	send(B, "leave")
	pass(11)
	send(A, "invite", 2)
	send(A, "setVisitors", "nobody")
	B:SetAttribute("HomeBaseReturn", 1)
	check(Home.back(B) == false and not Home.isInside(B), "в закрытый замок с Арены не вернуться")
	pass(11)
	send(A, "invite", 2)
	send(B, "visit", 1)
	check(Home.isInside(B), "в закрытый замок по новому приглашению войти можно")
	send(B, "leave")

	-- хозяин закрыл замок, пока гость собирался
	send(A, "setVisitors", "all")
	pass(0.6)
	ask(B, "visit", 1)
	ask(A, "setVisitors", "nobody")
	pass(0.3)
	check(not Home.isInside(B), "закрытый во время ожидания замок не пускает")

	-- сбой перестройки: прежний замок, раса и гости на месте
	send(A, "setVisitors", "all")
	send(B, "visit", 1)
	pass(5)
	local oldModel, spot = baseOf(A), B.Character.PrimaryPart.Position
	buildFails = true
	send(A, "setRace", "Midnight")
	buildFails = false
	check(oldModel ~= nil and baseOf(A) == oldModel and raceIn(A) == "Temple", "сбой перестройки оставляет прежний замок и расу")
	check(Home.isInside(B) and (B.Character.PrimaryPart.Position - spot).Magnitude < 1, "гость при сбое остаётся на месте")
	pass(5)
	send(A, "setRace", "Midnight")
	local left = 0
	for _, m in ipairs(workspace:FindFirstChild("HomeBases"):GetChildren()) do
		if m.Name == "HomeBase_1" then
			left += 1
		end
	end
	check(left == 1 and baseOf(A) ~= oldModel and raceIn(A) == "Midnight" and Home.isInside(B), "удачная перестройка меняет замок, гость внутри")

	-- гость перешёл из чужого замка к себе: опустевший чужой убирается
	send(A, "setVisitors", "all")
	send(B, "visit", 1)
	send(A, "setVisitors", "all")
	send(B, "enter")
	send(A, "setVisitors", "friends")
	pass(62)
	check(baseOf(A) == nil and baseOf(B) ~= nil, "замок, из которого ушли в другой замок, убирается")

	-- поток стуков от разных игроков
	pass(11)
	local before = count(A, "knock")
	for _, p in ipairs(crowd) do
		ask(p, "visit", 1)
	end
	check(count(A, "knock") - before == Rules.POPUP_MAX, "хозяину не больше трёх окон сразу")

	-- арка выхода: издалека и чужим не срабатывает
	local exit = baseOf(B):FindFirstChild("HomeExit")
	local veil, prompt
	for _, d in ipairs(exit:GetDescendants()) do
		if d.ClassName == "ProximityPrompt" then
			prompt, veil = d, d.Parent
		end
	end
	local root = B.Character.PrimaryPart
	root.CFrame = veil.CFrame * CFrame.new(0, 0, 60)
	prompt.Triggered:__fire(B)
	check(Home.isInside(B), "арка издалека не срабатывает")
	root.CFrame = veil.CFrame * CFrame.new(0, 0, 5)
	prompt.Triggered:__fire(A)
	prompt.Triggered:__fire(B)
	check(not Home.isInside(B), "арка вблизи выводит в лобби")

	-- матч забрал игрока, пока замок строился
	pass(62)
	pass(0.6)
	ask(B, "enter")
	B:SetAttribute("MatchSide", 2)
	pass(0.3)
	check(not Home.isInside(B) and B:GetAttribute("InHomeBase") == nil, "матч важнее входа в замок")

	-- покупка здания: только хозяин, рядом, за печати, один раз; сбой постройки печатей не стоит
	B:SetAttribute("MatchSide", nil)
	pass(1)
	send(B, "enter")
	check(B:GetAttribute("HomeRace") == "Kingdom" and B:GetAttribute("HomeOrigin") ~= nil, "клиент знает локацию базы")
	local function plot()
		local holder = baseOf(B):FindFirstChild("Plot_mill")
		return holder, holder:FindFirstChild("PlotSign")
	end
	local function buy(p)
		local _, sign = plot()
		if sign then
			p.Character.PrimaryPart.CFrame = sign.CFrame
			send(p, "buildPlot", "mill")
		end
	end
	local wallet = profiles[B].base.castles.Kingdom -- казна замка: лесопилка и рудник заведены при первом входе
	check(wallet ~= nil and wallet.sawmill and wallet.quarry, "у замка есть казна")
	send(B, "leave")
	wallet.since -= 3 * 3600
	pass(5)
	send(B, "enter")
	check(wallet.coins == 0, "вход сам не собирает доход")
	local function work(id, p)
		local h = baseOf(B):FindFirstChild("Work_" .. id):FindFirstChild("WorkHandle")
		p.Character.PrimaryPart.CFrame = h.CFrame
		h:FindFirstChild("WorkPrompt").Triggered:__fire(p)
	end
	work("sawmill", B)
	check(wallet.coins == 18, "доход за три часа собран у лесопилки: " .. wallet.coins)
	wallet.coins = 0
	buy(B)
	check(baseOf(B):GetAttribute("Houses") == nil and baseOf(B):FindFirstChild("House_1") == nil, "на новом острове домов нет")
	check(profiles[B].base.built["Kingdom.mill"] == nil, "без монет не построить")
	wallet.coins = 400
	B.Character.PrimaryPart.CFrame = B:GetAttribute("HomeOrigin") * CFrame.new(-20, 3, -20) -- в замке, но далеко от места
	local _, far = plot()
	check(far:FindFirstChild("PlotPrompt") ~= nil and far.Parent:FindFirstChild("Board") ~= nil, "у места табличка с кнопкой")
	send(B, "buildPlot", "mill")
	check(wallet.coins == 400, "издалека не построить")
	B.Character.PrimaryPart.CFrame = far.CFrame
	send(B, "setVisitors", "all")
	send(A, "visit", 2)
	buy(A)
	check(wallet.coins == 400 and Home.isInside(A), "гость не строит за хозяина")
	plotFails = true
	buy(B)
	check(wallet.coins == 400 and profiles[B].base.built["Kingdom.mill"] == nil and select(2, plot()) ~= nil, "сбой постройки не тратит монеты")
	plotFails = false
	buy(B)
	local holder, sign = plot()
	check(baseOf(B):GetAttribute("Houses") == 2 and baseOf(B):FindFirstChild("House_2") ~= nil, "вместе со зданием выросла деревня")
	check(wallet.coins == 280 + require("Economy").FIRST_BUILD_COINS and profiles[B].base.built["Kingdom.mill"] == true and holder:FindFirstChild("Mill") ~= nil and sign == nil, "здание куплено и стоит")
	send(B, "leave")
	send(A, "leave")
	check(B:GetAttribute("HomeRace") == nil, "после выхода свет базы не нужен")
	pass(62)
	send(B, "enter")
	holder = plot()
	check(wallet.coins == 280 + require("Economy").FIRST_BUILD_COINS and holder:GetAttribute("Built") == true, "после перестройки базы здание на месте")

	-- начальный квест: закрытый замок, гоблин, пристань, договор, лесопилка и рудник
	local N = newPlayer("Новичок", 20)
	profiles[N].base.quests, profiles[N].base.owned = {}, {}
	local base = profiles[N].base
	send(N, "enter")
	check(not Home.isInside(N) and count(N, "needQuest") == 1, "без ключей замок закрыт, игрока ведут к гоблину")
	send(N, "questStart")
	check(base.quests.Kingdom == nil and not Home.isInside(N), "издалека квест не взять")
	local lobbyCastle = Instance.new("Model")
	lobbyCastle.Name = "LobbyCastle"
	lobbyCastle.Parent = workspace
	local goblinModel = Instance.new("Model")
	goblinModel.Name = "QuestGoblin"
	goblinModel.Parent = lobbyCastle
	local counter = Instance.new("Part")
	counter.Name, counter.CFrame, counter.Parent = "Counter", CFrame.new(1500, 60, 0), goblinModel
	N.Character.PrimaryPart.CFrame = CFrame.new(1505, 61, 0)
	send(N, "sign")
	check(base.quests.Kingdom == nil, "договор из лобби не подписать")
	send(N, "questStart")
	check(base.quests.Kingdom == "sail" and Home.isInside(N), "гоблин отвёз в замок")
	local origin = N:GetAttribute("HomeOrigin")
	check(origin and (origin:PointToObjectSpace(N.Character.PrimaryPart.Position) - Vector3.new(60, 3.5, -60)).Magnitude < 1, "первый приход на пристань")
	local function use(holder, handleName, promptName, p)
		local h = baseOf(N):FindFirstChild(holder):FindFirstChild(handleName)
		check(h:FindFirstChild(promptName).HoldDuration == 0, "кнопка срабатывает без удержания: " .. holder)
		p.Character.PrimaryPart.CFrame = h.CFrame
		h:FindFirstChild(promptName).Triggered:__fire(p)
	end
	use("Work_sawmill", "WorkHandle", "WorkPrompt", N)
	check(next(base.castles) == nil, "до договора лесопилку не поставить")
	send(N, "sign")
	check(base.quests.Kingdom == "sail", "вдали от стола договор не подписать")
	use("QuestDesk", "DeskHandle", "WorkPrompt", N)
	check(count(N, "contract") == 1, "у стола открывается договор")
	send(N, "sign")
	check(base.quests.Kingdom == "signed" and count(N, "keys") == 1, "договор подписан, ключи выданы")
	use("Work_sawmill", "WorkHandle", "WorkPrompt", N)
	check(base.castles.Kingdom.sawmill and not base.castles.Kingdom.quarry and base.quests.Kingdom == "sawmill", "лесопилка стоит")
	use("Work_quarry", "WorkHandle", "WorkPrompt", N)
	check(base.castles.Kingdom.quarry and base.quests.Kingdom == "quarry" and count(N, "questDone") == 0, "каменоломня стоит, работа ещё не сдана")
	local mill = baseOf(N):FindFirstChild("Plot_mill")
	base.castles.Kingdom.coins = 1000
	send(N, "buildPlot", "mill")
	check(mill:FindFirstChild("PlotSign") == nil and base.castles.Kingdom.coins == 1000, "до сдачи квеста места закрыты")
	base.castles.Kingdom.coins = 0
	send(N, "report")
	check(base.quests.Kingdom == "quarry", "издалека работу не сдать")
	N.Character.PrimaryPart.CFrame = baseOf(N):FindFirstChild("QuestGoblin"):FindFirstChild("Counter").CFrame
	send(N, "report")
	send(N, "report")
	check(base.quests.Kingdom == "done" and count(N, "questDone") == 1, "работа сдана один раз")
	check(mill:FindFirstChild("PlotSign") ~= nil, "после сдачи появились таблички")
	pass(2)
	local ghost = mill:FindFirstChild("Ghost")
	check(ghost ~= nil and #ghost:GetChildren() == 1 and ghost:FindFirstChild("Mill").Transparency == 1 and not ghost:FindFirstChild("Mill").CanCollide, "контур здания готов и невидим")
	base.castles.Kingdom.since -= 2 * 3600
	send(N, "setVisitors", "all")
	send(A, "visit", 20)
	use("Work_quarry", "WorkHandle", "WorkPrompt", A)
	check(Home.isInside(A) and base.castles.Kingdom.coins == 120, "гость чужой доход не собирает")
	use("QuestDesk", "DeskHandle", "WorkPrompt", N)
	check(count(N, "desk") == 1, "после договора стол показывает казну")
	send(N, "collect")
	check(base.castles.Kingdom.coins == 132, "сбор у стола: " .. base.castles.Kingdom.coins)
	send(N, "exchange")
	check(base.castles.Kingdom.coins == 132, "до первого здания монеты не меняются")
	base.built["Kingdom.mill"] = true
	send(N, "exchange")
	check(base.castles.Kingdom.coins == 132, "без числа печатей обмена нет")
	send(N, "exchange", 3)
	check(base.castles.Kingdom.coins == 102, "обмен берёт не больше, чем было на кнопке")
	send(N, "exchange", 10)
	check(base.castles.Kingdom.coins == 2, "после первого здания обмен работает")
	base.built["Kingdom.mill"] = nil
	pass(5)
	-- покупка базы в лавке: клиент сразу получает новое состояние
	local states = #__FIRED
	profileChanged(N, { base = { owned = {} } })
	states = #__FIRED
	profileChanged(N, { base = { owned = {} } })
	check(#__FIRED == states, "лишних состояний клиенту не шлём")
	profileChanged(N, { base = { owned = { Midnight = true } } })
	check(#__FIRED == states + 1, "после покупки базы окно «Мой замок» обновляется")
	-- вторая база: куплена, но закрыта, пока её квест не взят у гоблина на площади
	send(N, "leave")
	base.owned.Midnight = true
	pass(5)
	send(N, "enter", "Midnight")
	check(not Home.isInside(N) and raceIn(N) == "Kingdom" and count(N, "needQuest") == 2, "купленная база ждёт квеста у гоблина")
	send(N, "questStart", "Midnight")
	check(base.quests.Midnight == nil, "издалека квест второй базы не взять")
	N.Character.PrimaryPart.CFrame = CFrame.new(1505, 61, 0)
	send(N, "questStart", "Pirates")
	check(base.quests.Pirates == nil and base.quests.Midnight == nil, "квест некупленной базы не взять")
	send(N, "leave")
	pass(5)
	N.Character.PrimaryPart.CFrame = CFrame.new(1505, 61, 0)
	send(N, "questStart", "Midnight")
	check(base.quests.Midnight == "sail" and base.quests.Kingdom == "done" and raceIn(N) == "Midnight" and Home.isInside(N), "квест второй базы взят, гоблин отвёз на неё")
	check(base.castles.Midnight == nil or not base.castles.Midnight.sawmill, "на второй базе лесопилку ставит игрок")
	use("QuestDesk", "DeskHandle", "WorkPrompt", N)
	send(N, "sign")
	use("Work_sawmill", "WorkHandle", "WorkPrompt", N)
	use("Work_quarry", "WorkHandle", "WorkPrompt", N)
	N.Character.PrimaryPart.CFrame = baseOf(N):FindFirstChild("QuestGoblin"):FindFirstChild("Counter").CFrame
	local home = base.castles.Kingdom.coins
	send(N, "report")
	send(N, "report")
	check(base.quests.Midnight == "done" and base.castles.Midnight.coins == require("Economy").QUEST_COINS and base.castles.Kingdom.coins == home, "за квест второй базы монеты один раз и в её казну")

	-- кто играл до появления квеста: приходит на пристань с заданием, стоящие здания и монеты остаются, шаги не пропадают
	local O = newPlayer("Старожил", 21)
	local was = profiles[O].base
	was.quests.Kingdom, was.castles = "free", { Kingdom = { coins = 50, bank = 0, since = os.time(), extra = 0, sawmill = true, quarry = true } }
	N = O -- use и baseOf ниже про старожила
	send(O, "enter")
	check(was.quests.Kingdom == "sail" and (O:GetAttribute("HomeOrigin"):PointToObjectSpace(O.Character.PrimaryPart.Position) - Vector3.new(60, 3.5, -60)).Magnitude < 1, "старожил начинает квест на пристани")
	check(baseOf(O):FindFirstChild("Plot_mill"):FindFirstChild("PlotSign") == nil, "до сдачи квеста табличек нет")
	use("QuestDesk", "DeskHandle", "WorkPrompt", O)
	send(O, "sign")
	use("Work_quarry", "WorkHandle", "WorkPrompt", O)
	check(was.quests.Kingdom == "signed", "шаги по порядку")
	use("Work_sawmill", "WorkHandle", "WorkPrompt", O)
	use("Work_quarry", "WorkHandle", "WorkPrompt", O)
	O.Character.PrimaryPart.CFrame = baseOf(O):FindFirstChild("QuestGoblin"):FindFirstChild("Counter").CFrame
	send(O, "report")
	check(was.quests.Kingdom == "done" and was.castles.Kingdom.coins == 170, "старожил прошёл квест, монеты на месте")
	send(O, "leave")
	N = PlayersService:FindFirstChild("Новичок")

	-- прогресс подменили (тестовый режим): замок убран, гость в лобби, новый стоит по новому прогрессу
	send(N, "leave")
	pass(2)
	check(baseOf(N) ~= nil, "замок ещё стоит")
	check(Home.reset(N) == true and baseOf(N) == nil and not Home.isInside(A), "после подмены прогресса замка и гостей в нём нет")
	base.race, base.built = "Kingdom", { ["Kingdom.mill"] = true }
	pass(5)
	send(N, "enter")
	check(Home.isInside(N) and baseOf(N):FindFirstChild("Plot_mill"):GetAttribute("Built") == true, "новый замок построен по новому прогрессу")

	-- временная копия прогресса: постоянных шагов нет, после догрузки база строится по настоящему прогрессу
	local T = newPlayer("Временный", 22)
	local real, temp = profiles[T].base, table.clone(profiles[T].base)
	profiles[T] = table.clone(profiles[T])
	profiles[T].base = temp
	temp.quests, temp.castles, temp.built = { Kingdom = "free" }, {}, {}
	profileStatus = "readonly"
	N = T
	send(T, "enter")
	check(Home.isInside(T) and temp.quests.Kingdom == "free", "на временном прогрессе квест сам не начинается")
	send(T, "leave")
	pass(5)
	temp.quests.Kingdom = "signed"
	send(T, "enter")
	check(Home.isInside(T), "с временным прогрессом на свою базу пускают")
	use("Work_sawmill", "WorkHandle", "WorkPrompt", T)
	check(next(temp.castles) == nil and temp.quests.Kingdom == "signed", "на временном прогрессе лесопилку не поставить")
	temp.quests.Kingdom = "sail"
	T.Character.PrimaryPart.CFrame = baseOf(T):FindFirstChild("QuestDesk"):FindFirstChild("DeskHandle").CFrame
	send(T, "sign")
	check(temp.quests.Kingdom == "sail", "на временном прогрессе договор не подписать")
	profileStatus = "ok"
	real.quests, real.castles, real.built = { Kingdom = "done" }, { Kingdom = { coins = 50, bank = 0, since = os.time(), extra = 0, sawmill = true, quarry = true } }, { ["Kingdom.mill"] = true }
	profiles[T].base = real
	local before = baseOf(T)
	profileReloaded(T)
	pass(2)
	check(baseOf(T) ~= before and baseOf(T):FindFirstChild("Plot_mill"):GetAttribute("Built") == true and Home.isInside(T), "после догрузки прогресса база построена по нему, хозяин на ней")
	before = baseOf(T)
	profileReloaded(T)
	pass(1)
	check(baseOf(T) == before, "база по тому же прогрессу не перестраивается")
	-- те же здания, но другие жители и настройка гостей: пришедший по временной настройке уходит, позванный остаётся
	real.visitors = "all"
	send(T, "setVisitors", "all")
	send(A, "leave")
	send(B, "leave")
	pass(5)
	send(A, "visit", 22)
	real.visitors = "nobody"
	send(T, "invite", 2)
	send(B, "visit", 22)
	check(Home.isInside(A) and Home.isInside(B), "двое гостей в замке")
	real.residents = { "Kingdom.Archer" }
	local people = baseOf(T):FindFirstChild("Residents")
	profileReloaded(T)
	pass(2)
	check(baseOf(T) == before and baseOf(T):FindFirstChild("Residents") ~= people, "жители обновились без перестройки базы")
	check(not Home.isInside(A) and Home.isInside(B) and Home.isInside(T), "гость, которого хозяин не пускает, ушёл, позванный остался")
	real.quests = {}
	profileReloaded(T)
	pass(2)
	check(baseOf(T) == nil and not Home.isInside(T), "настоящий прогресс базу ещё не открыл: игрок в лобби")
	N = PlayersService:FindFirstChild("Новичок")

	-- упал в ущелье: обратно ко входу, а не в никуда
	N.Character.PrimaryPart.CFrame = N:GetAttribute("HomeOrigin") * CFrame.new(20, -90, 20)
	pass(2)
	check(Home.isInside(N) and N.Character.PrimaryPart.Position.Y > 0, "упавший возвращается на базу")

	-- хозяин вышел из игры, у гостя мир лобби грузится долго: пол под ним стоит, пока его не перенесли
	send(N, "setVisitors", "all")
	send(A, "visit", 20)
	check(Home.isInside(A), "гость в замке")
	local cleared = 0
	local fill = workspace.Terrain.FillBlock
	rawset(workspace.Terrain, "FillBlock", function(...)
		cleared += 1
		return fill(...)
	end)
	local model, count0 = baseOf(N), #workspace:FindFirstChild("HomeBases"):GetChildren()
	streaming = 3
	PlayersService.PlayerRemoving:__fire(N)
	N.Parent = nil
	check(not Home.isInside(A) and baseOf(N) == nil and model.Parent ~= nil and cleared == 0, "пока гостя переносят, пол стоит")
	pass(2)
	check(model.Parent ~= nil and cleared == 0, "и через две секунды стоит")
	pass(2)
	check(model.Parent == nil and cleared == 1 and #workspace:FindFirstChild("HomeBases"):GetChildren() == count0 - 1, "гостя перенесли, база убрана")
	streaming = 0

	-- локация не построилась: её рельеф тоже убран
	local F = newPlayer("Сбой", 22)
	cleared, landFails = 0, true
	send(F, "enter")
	landFails = false
	check(not Home.isInside(F) and baseOf(F) == nil and cleared == 1, "после сбоя постройки рельефа нет")

	print(string.format("-- свой замок, вход и приглашения: проверок %d, ошибок %d", total, failed))
	assert(failed == 0, "вход и приглашения в замке")
end
-- Кроны между камерой и героем: настоящий Canopy.client.lua
if SCENARIO == "canopy" then
	local Rules = require("CanopyRules")
	local tree = Instance.new("Part")
	tree.Name, tree.Size, tree.CFrame, tree.Parent = "Green_Olive", Vector3.new(25, 17, 25), CFrame.new(0, 8.5, 0) * CFrame.Angles(0, 1, 0), workspace
	tree:AddTag(Rules.TAG)
	local me, character, root = Instance.new("Player"), Instance.new("Model"), Instance.new("Part")
	game:GetService("Players").LocalPlayer = me
	root.Name, root.Parent = "HumanoidRootPart", character
	me.Character = character
	local camera = Instance.new("Camera")
	camera.CameraType = Enum.CameraType.Custom
	workspace.CurrentCamera = camera
	local world = Instance.new("Folder")
	world.Parent = workspace
	Visuals.Landmarks.build(world, Visuals.Geo, Config, Visuals.Landmarks.sites(Visuals.Geo, Config))
	Visuals.Camps.build(world, Visuals.Geo, Visuals.Camps.sites(Visuals.Geo, Config, Visuals.Landmarks.sites(Visuals.Geo, Config)))
	local blocks = game:GetService("CollectionService"):GetTagged(Rules.BLOCK_TAG)
	-- деревья своей базы приезжают заготовками LobbyHD: кроны тоже тают, а дома и дальняя роща нет
	local store = Instance.new("Folder")
	store.Name, store.Parent = "HDModels", game:GetService("ServerStorage")
	local homes = Instance.new("Folder")
	homes.Parent = workspace
	local LobbyHD = require("LobbyHD")
	local tagged = { Green_Cypress = true, Haven_PalmA = true, Lotus_Pine_1 = true, Night_TreeB = true, Green_CypressFar = false, Isle_Tall = false }
	local homeX = 1000
	for name in pairs(tagged) do
		local m, p = Instance.new("Model"), Instance.new("Part")
		m.Name, p.Size, p.Parent, m.Parent = name, Vector3.new(7, 25, 7), m, store
		homeX += 200
		LobbyHD.site(homes, name, CFrame.new(homeX, 0, 0), { 75, 25, 75 }, {})
	end
	LobbyHD.apply(homes)
	require("Canopy")
	local function look(eye, hero, seconds)
		camera.CFrame, root.CFrame = CFrame.new(eye), CFrame.new(hero)
		for _ = 1, seconds * 60 do
			game:GetService("RunService").RenderStepped:__fire(1 / 60)
		end
		return tree.LocalTransparencyModifier or 0
	end
	local far, near = Vector3.new(60, 9, 20), Vector3.new(60, 3, 8)
	assert(look(far, near, 1) == 0, "дерево в стороне целое")
	assert(look(Vector3.new(0, 9, 24), Vector3.new(0, 3, 14), 1) == Rules.Between, "дерево за героем не прозрачное")
	assert(look(Vector3.new(0, 9, 2), Vector3.new(0, 3, -12), 1) == Rules.Inside, "камера в кроне, а листья видны")
	assert(look(far, near, 1) == 0, "крона не вернулась")
	do -- камера ходит по самому краю кроны: дерево не мигает (отчёты dot 415 и 416)
		local inside, outside = Vector3.new(0, 9, 24), Vector3.new(60, 9, 20)
		look(inside, Vector3.new(0, 3, 14), 1)
		for _ = 1, 10 do
			assert(look(outside, near, 0.1) == Rules.Between, "крона мигает на краю")
			look(inside, Vector3.new(0, 3, 14), 0.1)
		end
		assert(look(far, near, 1) == 0, "крона не вернулась после края")
	end
	look(Vector3.new(0, 9, 2), Vector3.new(0, 3, -12), 1)
	assert(look(Vector3.new(400, 9, 2), Vector3.new(400, 3, -12), 1.5) == 0, "уехали далеко, а крона прозрачная")
	look(Vector3.new(0, 9, 2), Vector3.new(0, 3, -12), 1)
	camera.CameraType = Enum.CameraType.Scriptable
	assert(look(Vector3.new(0, 9, 2), Vector3.new(0, 3, -12), 1) == 0, "в заставке деревья должны быть целыми")
	do
		camera.CameraType = Enum.CameraType.Custom
		for _, site in ipairs(homes:GetChildren()) do
			local name, p = site:GetAttribute("HD"), site:FindFirstChildWhichIsA("BasePart", true)
			assert(p and p:HasTag(Rules.TAG) == tagged[name], name .. ": метка кроны стоит не там")
			local eye = p.Position + Vector3.new(0, 5, 0)
			look(eye, eye + Vector3.new(0, -14, 14), 1)
			assert((p.LocalTransparencyModifier or 0) == (tagged[name] and Rules.Inside or 0), name .. ": камера внутри, прозрачность не та")
		end
		look(far, near, 1)
	end
	-- мельница: прозрачны все её детали и крылья, стены остаются твёрдыми
	assert(#blocks > 0, "постройки не помечены")
	local kinds = {}
	for _, b in ipairs(blocks) do
		kinds[b.Name] = (kinds[b.Name] or 0) + 1
	end
	for name, n in pairs({ Windmill = 2, Spinner = 3, Watermill = 1, Tent = 6, Ruin = 1 }) do
		assert(kinds[name] == n, name .. ": помечено " .. tostring(kinds[name]) .. " из " .. n)
	end
	camera.CameraType = Enum.CameraType.Custom
	for _, b in ipairs(blocks) do
		local box, size = b:GetAttribute("ViewCenter"), b:GetAttribute("ViewSize")
		local parts = {}
		for _, d in ipairs(b:GetDescendants()) do
			if d:IsA("BasePart") then
				table.insert(parts, d)
			end
		end
		local out = size.Z / 2 + 10
		look((box * CFrame.new(0, 0, out)).Position, (box * CFrame.new(0, 0, -out)).Position, 1)
		for _, d in ipairs(parts) do
			assert(d.LocalTransparencyModifier == Rules.BlockBetween, b.Name .. ": деталь не прозрачная")
		end
		look(Vector3.new(4000, 9, 2), Vector3.new(4000, 3, -12), 1.5)
		for _, d in ipairs(parts) do
			assert(d.LocalTransparencyModifier == 0, b.Name .. ": деталь не вернулась")
		end
		if b.Name == "Windmill" then
			print("-- мельница: коробка", size, "деталей", #parts)
		end
	end
	print("-- кроны и постройки (" .. #blocks .. "): прозрачность включается и возвращается")
end

if SCENARIO == "sites" then
	local sites = Visuals.Landmarks.sites(Visuals.Geo, Config)
	for _, s in ipairs(sites) do
		print("-- site", s.kind, s.x, s.z, s.r, s.h)
	end
	-- предметы лагерей: что встало и на сколько стадов от центра
	for _, s in ipairs(Visuals.Camps.sites(Visuals.Geo, Config, sites)) do
		if s.kind == "campItem" then
			for _, c in ipairs(Config.Creeps.camps) do
				if c.kind == s.camp then
					local dx, dz = s.x - (s.side == 1 and -1 or 1) * c.x, s.z - c.z
					print("-- item", s.camp, s.side, s.what, string.format("%.1f", math.sqrt(dx * dx + dz * dz)))
				end
			end
		end
	end
end

-- Прокачка в бою (LevelUpFX, XpShow, полоска SkillsUI): опыт за кэмп, новый уровень, окно выбора усиления.
-- levelup@640x340 печатает ещё и рамки по кадрам, чтобы нарисовать их
if SCENARIO == "levelup" then
	local clock = 100
	os = setmetatable({ clock = function() return clock end }, { __index = os })
	local later = {}
	task.wait = function()
		if coroutine.isyieldable() then
			coroutine.yield()
		end
	end
	task.spawn = function(f, ...)
		local ok, err = coroutine.resume(coroutine.create(f), ...)
		assert(ok, err)
	end
	task.delay = function(t, f, ...) table.insert(later, { clock + t, f, ... }) end
	local RS, Run = game:GetService("ReplicatedStorage"), game:GetService("RunService")
	local function folder(name, kids)
		local f = Instance.new("Folder")
		f.Name, f.Parent = name, RS
		for _, k in ipairs(kids or {}) do
			local r = Instance.new("RemoteEvent")
			r.Name, r.Parent = k, f
		end
		return f
	end
	folder("Shared")
	local hit = folder("HeroRemotes", { "Skill", "ChooseClass", "Hit" }).Hit
	local me = Instance.new("Player")
	local pg = Instance.new("PlayerGui")
	pg.Name, pg.Parent = "PlayerGui", me
	game:GetService("Players").LocalPlayer = me
	local character = Instance.new("Model")
	local root = Instance.new("Part")
	root.Name, root.Parent = "HumanoidRootPart", character
	root.CFrame = CFrame.new(0, 3, 0)
	character.Parent = workspace
	me.Character = character
	me:SetAttribute("HeroClass", "mage")
	local battleUi, lobbyBox = Instance.new("ScreenGui"), Instance.new("Frame")
	battleUi.Name, battleUi.Parent = "BattleUI", pg
	lobbyBox.Name, lobbyBox.Visible, lobbyBox.Parent = "LobbyBox", false, battleUi

	local failed = 0
	local function check(ok, text)
		if not ok then
			failed += 1
			print("-- НЕ ТАК: " .. text)
		end
	end
	local W, H
	local function screen(w, h, touch)
		W, H = w, h
		local UIS = game:GetService("UserInputService")
		UIS.TouchEnabled, UIS.KeyboardEnabled, UIS.MouseEnabled = touch, not touch, not touch
		workspace.CurrentCamera = { ViewportSize = Vector2.new(w, h), CFrame = CFrame.new(0, 12, 14), WorldToViewportPoint = function(_, p)
			return Vector3.new(w / 2 + p.X * h / 24, h * 0.56 - (p.Y - 3) * h / 24, 20), true
		end }
	end
	local pw, ph = string.match(RACE or "", "(%d+)x(%d+)")
	local dumping = pw ~= nil
	screen(tonumber(pw) or 640, tonumber(ph) or 340, not pw or tonumber(ph) < 700)
	local function rect(obj)
		if obj.ClassName == "ScreenGui" then
			return 0, 0, W, H, 1
		end
		local px, py, w0, h0, ps = rect(obj.Parent)
		local own = obj:FindFirstChildOfClass("UIScale")
		local s, S, P, A = own and own.Scale or 1, obj.Size, obj.Position or UDim2.new(), obj.AnchorPoint or Vector2.zero
		local w, h = (S.X.Scale * w0 + S.X.Offset * ps) * s, (S.Y.Scale * h0 + S.Y.Offset * ps) * s
		return px + P.X.Scale * w0 + P.X.Offset * ps - A.X * w, py + P.Y.Scale * h0 + P.Y.Offset * ps - A.Y * h, w, h, ps * s
	end
	require("SkillsUI")
	require("LevelUpFX")
	local fx, skills = pg.LevelUpFX, pg.SkillsUI
	local pick, up = pg.SkillsModal.Pick, pg.SkillsModal.Upgrade
	local bar = skills.Level
	local function dump(t)
		if not dumping then
			return
		end
		print(string.format("-- FRAME %.2f", t))
		for _, g in ipairs({ skills, pg.SkillsModal, fx }) do
			for _, d in ipairs(g:GetDescendants()) do
				local o, on = d, d:IsA("GuiObject") and d.Name ~= "ClassButton"
				while on and o ~= g do
					on, o = o.Visible ~= false, o.Parent
				end
				if on then
					local x, y, w, h = rect(d)
					local c, tc = d.BackgroundColor3 or Color3.new(1, 1, 1), d.TextColor3 or Color3.new(1, 1, 1)
					local st = d:FindFirstChildOfClass("UIStroke")
					print("-- G\t" .. table.concat({ x, y, w, h, d.Rotation or 0, d.BackgroundTransparency or 0, c.R, c.G, c.B, tc.R, tc.G, tc.B,
						d.TextScaled and 1 or 0, d.TextSize or 12, d.TextXAlignment and d.TextXAlignment.Name or "Center", d:FindFirstChildOfClass("UICorner") and 1 or 0,
						st and st.Transparency or 1, st and st.Thickness or 0, d.TextTransparency or 0, d.Text or "" }, "\t"))
				end
			end
		end
	end
	local seen, sideChecked = {}, false
	local function pass(seconds, dt, each)
		local t = 0
		while t < seconds do
			clock += dt
			t += dt
			for i = #later, 1, -1 do
				if later[i][1] <= clock then
					local l = table.remove(later, i)
					l[2](table.unpack(l, 3))
				end
			end
			local x, y, w, h = rect(bar)
			bar.AbsolutePosition, bar.AbsoluteSize = Vector2.new(x, y), Vector2.new(w, h)
			local slot = skills:FindFirstChild("Slot_Q", true)
			x, y, w, h = rect(slot)
			slot.AbsolutePosition, slot.AbsoluteSize = Vector2.new(x, y), Vector2.new(w, h)
			Run.Heartbeat:__fire(dt)
			Run.RenderStepped:__fire(dt)
			dump(t)
			if each then
				each(t)
			end
		end
	end

	-- лобби, своя база и Коридор: шара уровня нет, и смена размера окна её не возвращает
	for _, where in ipairs({ "Lobby", "InHomeBase", "InTrials" }) do
		me:SetAttribute(where, "x")
		local touch = game:GetService("UserInputService").TouchEnabled
		for _, size in ipairs({ { 640, 340, true }, { 1024, 768, true }, { 1280, 720, false } }) do
			screen(size[1], size[2], size[3])
			require("UiFit").noteInput(size[3] and Enum.UserInputType.Touch or Enum.UserInputType.Keyboard)
			check(not bar.Visible, where .. ": виден шар уровня, экран " .. size[1])
		end
		me:SetAttribute(where, nil)
		screen(tonumber(pw) or 640, tonumber(ph) or 340, touch)
		require("UiFit").noteInput(touch and Enum.UserInputType.Touch or Enum.UserInputType.Keyboard)
	end
	-- начало матча
	me:SetAttribute("MatchSide", 1)
	me:SetAttribute("Skill_Q", "A")
	check(bar.Visible and pick.Visible == false, "в матче шар уровня виден, окна выбора нет")
	-- сервер: опыт, уровень и карточки меняются сразу, потом приходит место награды
	local function camp(xp, level, cards)
		me:SetAttribute("XP", (me:GetAttribute("XP") or 0) + xp)
		if level then
			me:SetAttribute("HeroLevel", level)
		end
		if cards then
			me:SetAttribute("Cards", cards)
		end
		hit.OnClientEvent:__fire({ position = Vector3.new(6, 4, -2), xp = xp })
	end
	local cards = {}
	for i, c in ipairs(Config.HeroUpgrades.cards) do
		cards[i] = i <= 3 and c.id or nil
	end
	for _, dt in ipairs(dumping and { 0.05 } or { 1 / 60, 1 / 7 }) do
		me:SetAttribute("MatchSide", nil)
		me:SetAttribute("XP", 0)
		me:SetAttribute("HeroLevel", 1)
		me:SetAttribute("Cards", nil)
		me:SetAttribute("MatchSide", 1)
		camp(150)
		local most = 0
		pass(2, dt, function()
			most = math.max(most, #fx:GetChildren())
		end)
		check(most > 3, "за опыт летят шарики")
		check(fx:FindFirstChild("LevelUp") == nil, "без нового уровня праздника нет")
		check(bar.Xp.Text == "150/200", "шар дошёл до 150: " .. tostring(bar.Xp.Text))
		-- новый уровень: окно само не открывается, шар зовёт к прокачке после праздника
		camp(100, 2, table.concat(cards, ","))
		check(not pick.Visible, "окно выбора ждёт праздника")
		local cardAt, pickAt, last = nil, nil, nil
		pass(5, dt, function(t)
			local c = fx:FindFirstChild("LevelUp")
			if c then
				cardAt = cardAt or t
				check(not pick.Visible, "окно выбора не ложится на надпись")
				last = c
				local x, y, w, h = rect(c)
				check(x >= 0 and y >= 0 and x + w <= W and y + h <= H * 0.5, "надпись на экране и выше героя")
				local tx, _, tw = rect(c.Title)
				check(tx >= 0 and tx + tw <= W, "заголовок нового уровня вылетает за край экрана")
				check(select(2, rect(c.Title)) >= y - 0.5, "заголовок нового уровня вырастает на верхнюю плашку")
				local q = skills:FindFirstChild("Slot_Q", true)
				if require("UiFit").compact(fx) and q then
					sideChecked = true
					check(x + w <= (rect(q)) - 8, "надпись о новом уровне задевает кнопку способности")
				end
				seen.title, seen.damage, seen.hp = c.Title.Text, c.Damage.Text, c.Health.Text
			end
			check(not pick.Visible and not up.Visible, "новый уровень открыл окно сам")
			if skills:FindFirstChild("Level"):GetAttribute("Ready") then
				pickAt = pickAt or t
				check(c == nil, "шар зовёт к прокачке до конца праздника")
			end
		end)
		check(cardAt ~= nil and seen.title == "УРОВЕНЬ 2!", "надпись: " .. tostring(seen.title))
		check(seen.damage == "УРОН +3" and seen.hp == "ЗДОРОВЬЕ +25", "прибавка мага: " .. tostring(seen.damage) .. ", " .. tostring(seen.hp))
		check(#cards < 3 or pickAt ~= nil, "после праздника шар зовёт к прокачке")
		check(bar.Number.Text == "2", "на шаре второй уровень: " .. bar.Number.Text)
		bar.Activated:__fire()
		check(skills:FindFirstChild("Up_Q", true).Visible or skills.UpHero1.Visible, "нажатие на шар зажгло способности")
		-- опыт копится, пока прокачкой не воспользовались
		camp(20)
		pass(2, dt)
		check(bar.Xp.Text == "70/180", "опыт идёт и до прокачки: " .. bar.Xp.Text)
		check(#fx:GetChildren() == 1, "после праздника на экране ничего не осталось")
		print(string.format("-- кадр %.3f с: надпись через %.2f с, шар зовёт через %.2f с, рамок в слое до %d", dt, cardAt or -1, pickAt or -1, most))
	end
	-- 3 уровень: названа новая способность
	camp(200, 3)
	local news, newsFor = nil, 0
	pass(5, 0.05, function()
		local c = fx:FindFirstChild("LevelUp")
		local l = c and c:FindFirstChild("News")
		if l and l.Text ~= "" and (l.TextTransparency or 0) == 0 then
			news, newsFor = l.Text, newsFor + 0.05
		end
	end)
	check(news == "Новое: вторая способность" and newsFor >= 1.2, string.format("новинка 3 уровня: %s, %.2f с", tostring(news), newsFor))
	print(string.format("-- 3 уровень: «%s» видно %.2f с", tostring(news), newsFor))
	-- матч кончился посреди праздника: всё убирается
	camp(300, 4)
	pass(0.4, 0.05)
	me:SetAttribute("MatchSide", nil)
	check(#fx:GetChildren() == 1, "конец матча убирает шарики и надпись")
	pass(2, 0.05)
	-- опыт дали, и матч тут же кончился: шарики старого боя не вылетают
	me:SetAttribute("MatchSide", 1)
	camp(20)
	me:SetAttribute("MatchSide", nil)
	pass(0.3, 0.05, function()
		check(#fx:GetChildren() == 1, "шарики старого боя после сброса")
	end)
	check(failed == 0 and fx:FindFirstChild("LevelUp") == nil, "после матча праздника нет")
	-- фраза над героем стоит, пока её читают; короткие надписи прежние (отчёт dot 376)
	do
		local Note = require("NoteText")
		local body = Instance.new("Part")
		body.CFrame, body.Parent = CFrame.new(0, 5, 0), workspace
		check(not Note.show(Vector3.new(0, 8, 0), "куплено", Color3.new(1, 1, 1), body) and body:FindFirstChild("NoteText") == nil, "короткая надпись стала фразой")
		for _, text in ipairs({ "не хватает реликвий", "Передышка: ворота закрыты до начала хода" }) do
			check(Note.show(Vector3.new(0, 8, 0), text, Color3.new(1, 1, 1), body) and Note.time(text) >= 2.5, "фраза гаснет раньше, чем её прочтут: " .. text)
		end
		local n = 0
		for _, c in ipairs(body:GetChildren()) do
			n += c.Name == "NoteText" and 1 or 0
		end
		check(n == 2, "непрочитанная фраза над героем пропала: " .. n)
		local lift, half = 0, 0
		for _, c in ipairs(body:GetChildren()) do
			local g = c:FindFirstChildOfClass("BillboardGui")
			lift, half = math.max(lift, g.SizeOffset and g.SizeOffset.Y * g.Size.Y.Offset or 0), half + g.Size.Y.Offset / 2
		end
		check(lift >= half - 0.01, "фразы над героем легли друг на друга")
		Note.show(Vector3.new(0, 8, 0), "Передышка: ворота закрыты до начала хода", Color3.new(1, 1, 1), body)
		n = 0
		for _, c in ipairs(body:GetChildren()) do
			n += c.Name == "NoteText" and 1 or 0
		end
		check(n == 2, "повтор нижней фразы: верхняя пропала или встала третья строка: " .. n)
		body:Destroy()
	end
	-- гоблин в лавке: модель пришла без тела, тело позже — всё равно оживает (отчёт dot 269)
	do
		require("GoblinLife")
		local altars = workspace:FindFirstChild("HeroAltars") or Instance.new("Folder")
		altars.Name, altars.Parent = "HeroAltars", workspace
		local shop, counter = Instance.new("Model"), Instance.new("Part")
		shop.Name, counter.Name = "Goblin1", "Counter"
		counter.Size, counter.CFrame, counter.Parent = Vector3.new(8, 3, 2), CFrame.new(0, 1.5, 0), shop
		shop.Parent = altars
		pass(3, 0.05)
		local body = Instance.new("Part")
		body.Name, body.Size, body.CFrame, body.Parent = "Body", Vector3.new(2, 3, 2), CFrame.new(0, 4, 3), shop
		local from = body.CFrame.Position
		local moved = 0
		pass(4, 0.05, function()
			moved = math.max(moved, (body.CFrame.Position - from).Magnitude)
		end)
		check(moved > 0.02, "гоблин, чьё тело пришло позже лавки, стоит неподвижно")
		-- голова пришла ещё позже: двигается и она, а тело не уплыло с места
		local head = Instance.new("Part")
		head.Name, head.Size, head.CFrame, head.Parent = "Head", Vector3.new(1, 1, 1), CFrame.new(0, 6, 3), shop
		shop.DescendantAdded:__fire(head) -- заглушка сама это событие не шлёт
		local headFrom, headMoved, drift = head.CFrame.Position, 0, 0
		pass(5, 0.05, function()
			headMoved = math.max(headMoved, (head.CFrame.Position - headFrom).Magnitude)
			drift = math.max(drift, (body.CFrame.Position - from).Magnitude)
		end)
		check(headMoved > 0.02, "голова гоблина, пришедшая позже тела, стоит неподвижно")
		check(drift <= 0.6, "тело гоблина уплыло после пересборки: " .. drift)
		shop:Destroy()
	end
	check(sideChecked or dumping, "надпись и кнопка способности на телефоне не сверены")
	print("-- прокачка в бою: ошибок " .. failed)
	assert(failed == 0, "прокачка в бою")
end

-- Жители замка у игрока (HomeResidents): замок убрали раньше, чем его учли, и ту же модель несколько раз вернули.
-- Подписок после каждого возврата должно быть столько же, а после уборки не должно оставаться ни одной.
if SCENARIO == "residents" then
	local folder = Instance.new("Folder")
	folder.Name, folder.Parent = "HomeBases", workspace
	__CACHE.Puppet = { collect = function() end, pose = function() end }
	local later = {}
	task.defer = function(f, ...)
		local args = table.pack(...)
		table.insert(later, function() f(table.unpack(args, 1, args.n)) end)
	end
	local function flush()
		local now = later
		later = {}
		for _, f in ipairs(now) do
			f()
		end
	end
	local base, residents, unit, root = Instance.new("Model"), Instance.new("Folder"), Instance.new("Model"), Instance.new("Part")
	base:SetAttribute("Origin", CFrame.new(0, 12, -1800))
	base:SetAttribute("Race", "Kingdom")
	residents.Name, residents.Parent = "Residents", base
	unit:SetAttribute("Resident", true)
	root.Size, root.CFrame, root.Parent = Vector3.new(1, 2, 1), CFrame.new(0, 14, -1800), unit
	unit.PrimaryPart, unit.Parent = root, residents
	require("HomeResidents")

	local signals = { base.ChildAdded, base.ChildRemoved, residents.ChildAdded, residents.ChildRemoved, unit.DescendantAdded }
	local function links()
		local n = 0
		for _, s in ipairs(signals) do
			n += #s.handlers
		end
		return n
	end
	local function put()
		base.Parent = folder
		folder.ChildAdded:__fire(base)
	end
	local function take()
		base.Parent = nil
		folder.ChildRemoved:__fire(base)
	end
	put()
	take()
	flush()
	assert(links() == 0, "жители: убранный до учёта замок остался в памяти")
	for i = 1, 10 do
		put()
		flush()
		assert(links() == 5, "жители: подписок после возврата " .. i .. ": " .. links())
		residents.ChildAdded:__fire(unit) -- второй отложенный учёт того же жителя
		flush()
		assert(links() == 5, "жители: житель учтён дважды")
		take()
		assert(links() == 0, "жители: после уборки замка остались подписки")
	end
	print("-- жители замка: 10 возвратов той же модели, подписки не копятся")
end
