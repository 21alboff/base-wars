-- ModuleScript "LookDraw" -> StarterPlayerScripts.Client
-- Рисует дополнительные облики зданий своей базы: другую модель дома вместо обычной и другую обстановку комнаты.
-- Всё только на этом клиенте. Дом помечает сервер (HDModels.lookAt): LookFrame — середина подошвы, +Z наружу.
--   LookDraw.set(house, "facade", "Kingdom_Tavern" или nil)  — nil возвращает обычный вид
--   LookDraw.set(house, "interior", ...)
-- Модели кладёт в ReplicatedStorage.LookModels сервер (HomeBase.LookStock). Пока они едут, стоит обычный вид, а
-- вариант появится сам. Что где стоит в комнатах: Shared.LookRooms. Обычную мебель (атрибут Furn) вариант прячет.

local CollectionService = game:GetService("CollectionService")
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Looks = require(Shared:WaitForChild("BuildingLooks"))
local Rooms = require(Shared:WaitForChild("LookRooms"))
local Pictures = require(Shared:WaitForChild("LookPictures"))

local LookDraw = {}

local M = Enum.Material
local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end
local WOOD, DARK = rgb(74, 48, 32), rgb(38, 26, 18)
local FLOOR, WALL = Rooms.FLOOR, Rooms.WALL
local FLAME = "rbxassetid://121580757891592" -- кадры огня 8 на 8, tools/textures/assets.json, HearthFlame
local SMOKE = "rbxassetid://111961683959825" -- клубы дыма 4 на 4, там же, ChimneySmoke

------------------------------------------------------------------
-- Кисти. Рамка: x вправо, y вверх, z от двери к задней стене
------------------------------------------------------------------
local function brush(folder, frame)
	local b = {}
	local function put(size, cf, color, material, shape)
		local p = Instance.new("Part")
		if shape then
			p.Shape = shape
		end
		p.Name = "Look"
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
		p.CastShadow = false
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Size, p.Color, p.Material = size, color, material or M.SmoothPlastic
		p.CFrame = frame * cf
		p.Parent = folder
		return p
	end
	function b.box(x, y, z, sx, sy, sz, color, material)
		return put(Vector3.new(sx, sy, sz), CFrame.new(x, y, z), color, material)
	end
	-- плоский кружок на полу
	function b.disc(x, y, z, d, color, material)
		return put(Vector3.new(0.04, d, d), CFrame.new(x, y, z) * CFrame.Angles(0, 0, math.pi / 2), color, material, Enum.PartType.Cylinder)
	end
	-- круглое бревно вдоль x (along) или вдоль z
	function b.log(x, y, z, length, d, along, color)
		return put(Vector3.new(length, d, d), CFrame.new(x, y, z) * CFrame.Angles(0, along and 0 or math.pi / 2, 0), color, M.Wood, Enum.PartType.Cylinder)
	end
	-- невидимое твёрдое тело предмета
	function b.body(cf, size)
		local p = put(size, cf, Color3.new(1, 1, 1))
		p.Name = "LookBody"
		p.Transparency, p.CanCollide = 1, true
		return p
	end
	-- лестница: по TrussPart герой лезет сам, z — её середина
	function b.ladder(x, z, height, color)
		local p = Instance.new("TrussPart")
		p.Name, p.Anchored, p.Size, p.CFrame = "LookLadder", true, Vector3.new(2, height, 2), frame * CFrame.new(x, height / 2, z)
		p.Color, p.Material = color, M.Wood
		p.Parent = folder
		return p
	end
	function b.point(x, y, z)
		local p = put(Vector3.new(0.2, 0.2, 0.2), CFrame.new(x, y, z), Color3.new(1, 1, 1))
		p.Transparency = 1
		return p
	end
	-- плоская вещь на полу с картинкой сверху: верх картинки к задней стене
	function b.mat(x, y, z, w, d, picture, edge)
		local p = put(Vector3.new(w, 0.08, d), CFrame.new(x, y, z) * CFrame.Angles(0, math.pi, 0), edge, M.Fabric)
		local decal = Instance.new("Decal")
		decal.Face, decal.Texture = Enum.NormalId.Top, Pictures[picture]
		decal.Parent = p
		return p
	end
	-- плитка сверху коробки: рисунок повторяется каждые studs
	function b.tiled(x, y, z, sx, sy, sz, color, picture, studs)
		local p = put(Vector3.new(sx, sy, sz), CFrame.new(x, y, z), color, M.Marble)
		local t = Instance.new("Texture")
		t.Face, t.Texture, t.StudsPerTileU, t.StudsPerTileV = Enum.NormalId.Top, Pictures[picture], studs, studs
		t.Parent = p
		return p
	end
	-- расписное окно: at — середина на стене, out — куда смотрит. Стекло светится само и ночью
	function b.window(at, out, w, h, picture, sill)
		local cf = CFrame.lookAt(at, at + out)
		local p = put(Vector3.new(w, h, 0.16), cf, sill, M.Wood) -- пока картинка едет, видно доску в цвет рамы
		local g = Instance.new("SurfaceGui")
		g.Face, g.SizingMode, g.PixelsPerStud = Enum.NormalId.Front, Enum.SurfaceGuiSizingMode.PixelsPerStud, 90
		g.LightInfluence, g.Brightness, g.MaxDistance = 0.3, 1.25, 90
		local i = Instance.new("ImageLabel")
		i.BackgroundTransparency, i.BorderSizePixel, i.Size, i.Image = 1, 0, UDim2.fromScale(1, 1), Pictures[picture]
		i.Parent = g
		g.Parent = p
		put(Vector3.new(w + 0.3, 0.2, 0.45), cf * CFrame.new(0, -h / 2 - 0.05, -0.12), sill, M.Wood) -- подоконник
		return p
	end
	b.frame, b.folder = frame, folder
	return b
end

local function lamp(b, l)
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness = rgb(l[4][1], l[4][2], l[4][3]), l[5], l[6]
	light.Parent = b.point(l[1], l[2], l[3])
end

-- Живой огонь: одна картинка из 64 кадров, соседние языки перетекают друг в друга. size — ширина огня в стадах
local function fire(b, x, y, z, size)
	local core = b.point(x, y + size * 0.45, z)
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness = rgb(255, 150, 70), 7 * size, 1.1
	light.Parent = core
	local e = Instance.new("ParticleEmitter")
	e.Name = "Flame"
	e.Texture = FLAME
	e.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8
	e.FlipbookMode = Enum.ParticleFlipbookMode.Loop
	e.FlipbookFramerate = NumberRange.new(26)
	e.FlipbookStartRandom = true
	e.Size = NumberSequence.new(size)
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.25, 0.1),
		NumberSequenceKeypoint.new(0.75, 0.1), NumberSequenceKeypoint.new(1, 1) })
	e.LightEmission, e.LightInfluence = 0.7, 0
	e.Rate, e.Lifetime, e.Speed = 1.6, NumberRange.new(1.8), NumberRange.new(0)
	e.LockedToPart = true
	e:SetAttribute("KeepInLite", true) -- всего три частицы: в лёгкой графике огонь горит, гаснет только его лампа
	e.Parent = core
	CollectionService:AddTag(core, "LiveFire") -- свет дрожит вместе с огнём (Braziers)
end

-- Дым из трубы: редкие большие клубы растут, светлеют и тают
local function smoke(b, x, y, z)
	local e = Instance.new("ParticleEmitter")
	e.Name = "Smoke"
	e.Texture = SMOKE
	e.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
	e.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	e.Size = NumberSequence.new(1.6, 6.5)
	e.Color = ColorSequence.new(Color3.fromRGB(190, 188, 186), Color3.fromRGB(235, 235, 238))
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.12, 0.35),
		NumberSequenceKeypoint.new(0.6, 0.65), NumberSequenceKeypoint.new(1, 1) })
	e.LightInfluence = 1
	e.Rate, e.Lifetime, e.Speed = 1.6, NumberRange.new(5, 6.5), NumberRange.new(2, 2.6)
	e.Acceleration = Vector3.new(0.35, 0.05, 0.1)
	e.Rotation, e.RotSpeed = NumberRange.new(0, 360), NumberRange.new(-12, 12)
	e.EmissionDirection = Enum.NormalId.Top
	e.Parent = b.point(x, y, z)
end

------------------------------------------------------------------
-- Другие дома: огонь, дым и твёрдые детали, которых нет у обычного дома. Рамка: перед в -Z, середина стен в нуле
------------------------------------------------------------------
local function stock(name)
	local folder = ReplicatedStorage:FindFirstChild("LookModels")
	local m = folder and folder:FindFirstChild(name)
	local pieces = m and m:GetAttribute("Pieces")
	return pieces and #m:GetDescendants() >= pieces and m or nil
end

local HOUSES = {}
function HOUSES.Kingdom_Tavern(b)
	smoke(b, -8.9, 25, 0.6)
	fire(b, -7.3, 0.35, -11.65, 1.5)
	b.body(CFrame.new(-8.9, 5, 0.6), Vector3.new(4.2, 10, 4.2)) -- труба
	for _, e in ipairs({ -1, 1 }) do
		b.body(CFrame.new(e * 4.3, 6, -9.2), Vector3.new(1, 12, 1)) -- столбы балкона
	end
	b.body(CFrame.new(-7.3, 1.2, -11.6), Vector3.new(2.4, 2.4, 2.4)) -- котёл
end

function HOUSES.Kingdom_Citadel(b)
	local roses = stock("Look_House_Kingdom_Citadel_Roses"):Clone() -- вьющиеся розы на стенах отдельной моделью
	roses:PivotTo(b.frame * CFrame.new(0.37, -0.86, -0.48))
	roses.Parent = b.folder
	for _, x in ipairs({ -13.4, 13.4 }) do
		for _, z in ipairs({ -13.4, 13.4 }) do
			b.body(CFrame.new(x, 35, z), Vector3.new(3, 12, 3)) -- угловые башенки над площадкой крыши
		end
	end
	b.body(CFrame.new(-16.6, 5.6, 0), Vector3.new(4.6, 11.2, 11)) -- теплица
end

function HOUSES.Kingdom_Barracks(b)
	smoke(b, -8.6, 18.6, 5.6)
	for _, e in ipairs({ -1, 1 }) do
		b.body(CFrame.new(e * 4.9, 5, -10.7), Vector3.new(1, 10, 1)) -- столбы навеса у входа
	end
end

function HOUSES.Kingdom_Chapel(b)
	smoke(b, -4.3, 27.4, 5.2)
	b.body(CFrame.new(7.6, 11, -8.4) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(22, 6.8, 6.8)).Shape = Enum.PartType.Cylinder -- круглая башня
end

function HOUSES.Kingdom_Stable(b)
	b.body(CFrame.new(8, 0.8, -8), Vector3.new(4, 1.6, 1.6)) -- поилка
	b.body(CFrame.new(-7.6, 1.4, -7.8), Vector3.new(3.1, 2.8, 1.7)) -- тюки соломы
end

local TURN = math.rad(24) -- крылья мельницы, в секунду
function HOUSES.Kingdom_SiegeWorkshop(b)
	smoke(b, 7.4, 17.2, 5)
	for _, x in ipairs({ -8.7, 8.6 }) do
		b.body(CFrame.new(x, 1.1, -8.65), Vector3.new(1.8, 2.2, 1.8)) -- бочки
	end
	local sails = stock("Look_House_Kingdom_SiegeWorkshop_Sails"):Clone()
	local axis, half = b.frame * CFrame.new(0, 21.2, -7.5), CFrame.new(0, -9.4, 0) -- точка опоры модели внизу, ось в середине
	sails:PivotTo(axis * half)
	sails.Parent = b.folder
	local angle = 0
	local spin
	spin = RunService.Heartbeat:Connect(function(dt)
		if not sails:IsDescendantOf(workspace) then -- облик сняли или дом выгрузился
			spin:Disconnect()
			return
		end
		angle = (angle + TURN * dt) % (2 * math.pi)
		local camera = workspace.CurrentCamera
		if camera and (camera.CFrame.Position - axis.Position).Magnitude < 180 then
			sails:PivotTo(axis * CFrame.Angles(0, 0, angle) * half)
		end
	end)
end

require(script.Parent:WaitForChild("LookHouses"))(HOUSES, smoke, lamp)

------------------------------------------------------------------
-- Отделка комнат. W, H, D — размер комнаты
------------------------------------------------------------------
local INTERIORS = {}

local LOGS = { rgb(132, 88, 56), rgb(120, 78, 48), rgb(143, 97, 62) }
-- Охотничий дом: стены из брёвен, свои окна (настоящие стоят посередине стен и закрыты брёвнами), балки под потолком
function INTERIORS.Kingdom_Tavern(b, W, H, D)
	local x1, z1 = W / 2 - WALL, D / 2 - WALL
	local R, STEP, LOW, HIGH = 0.84, 0.79, 3.0, 6.0
	local n = 0
	-- u вдоль стены; place(u, off) — точка на расстоянии off от стены в комнату
	local function wall(L, windows, gap, along, place)
		for j = 0, math.floor((H - FLOOR - 0.4) / STEP) do
			local y = FLOOR + 0.39 + STEP * j
			local cuts = {}
			if y > LOW and y < HIGH then
				for _, u in ipairs(windows) do
					table.insert(cuts, { u - 1, u + 1 })
				end
			end
			if gap and y < gap[3] + 0.3 then
				table.insert(cuts, { gap[1], gap[2] })
			end
			table.sort(cuts, function(p, q)
				return p[1] < q[1]
			end)
			local from = -L / 2
			table.insert(cuts, { L / 2, L / 2 })
			for _, c in ipairs(cuts) do
				if c[1] - from > 0.15 then
					n += 1
					local x, z = place((from + c[1]) / 2, -0.24)
					b.log(x, y, z, c[1] - from, R, along, LOGS[(n * 7 + j) % 3 + 1])
				end
				from = c[2]
			end
		end
		local ax, az = place(0, 0)
		local bx, bz = place(0, 1)
		for _, u in ipairs(windows) do
			local x, z = place(u, 0.14)
			b.window(Vector3.new(x, 4.55, z), Vector3.new(bx - ax, 0, bz - az), 2.3, 3.05, "LookWindowHunter", WOOD)
		end
	end
	wall(2 * x1, { -3.85, 3.85 }, nil, true, function(u, off)
		return u, z1 - off
	end)
	wall(2 * x1, {}, { -2.7, 2.7, 7.2 }, true, function(u, off)
		return u, -z1 + off
	end)
	wall(2 * z1, { -4.15, -0.8 }, nil, false, function(u, off)
		return -x1 + off, u
	end)
	wall(2 * z1, { -3.4, 3.4 }, nil, false, function(u, off)
		return x1 - off, u
	end)
	for _, z in ipairs({ -4, -1.4, 1.2, 3.8 }) do
		b.log(0, H - 0.35, z, 2 * x1, 0.7, true, LOGS[2])
	end
end

local MARBLE, STONE = rgb(240, 233, 216), rgb(214, 204, 182)
-- Обычные полотнища на стенах тронного зала: с новыми витражами и троном не сочетаются
local function banners(p)
	return p.Name ~= "Wall" and math.min(p.Size.X, p.Size.Z) < 0.25 and p.Size.Y > 5
		or p.Material == M.Metal and p.Size.Y < 0.3 and math.max(p.Size.X, p.Size.Z) > 2.4 -- палка
end
for _, race in ipairs({ "Midnight", "Temple", "Pirates" }) do
	INTERIORS[race .. "_Citadel"] = function(_, _, _, _, hideWhere)
		hideWhere(banners)
	end
end

-- Королевский сад: мраморная плитка, перед троном мозаика с розой, каменные клумбы
function INTERIORS.Kingdom_Citadel(b, W, H, D, hideWhere)
	local x1, z1 = W / 2 - WALL, D / 2 - WALL
	hideWhere(banners)
	b.tiled(0, FLOOR + 0.04, 0, 2 * x1, 0.08, 2 * z1, MARBLE, "LookTileKingdom", 7)
	b.mat(0, FLOOR + 0.07, -2.9, 12.4, 12.4, "LookFloorKingdom", rgb(196, 152, 84))
	-- помост трона и две ступени перед ним: та же плитка поверх серого камня
	b.tiled(0, FLOOR + 0.31, z1 - 2.52, 10.1, 0.62, 5.06, MARBLE, "LookTileKingdom", 7)
	b.tiled(0, FLOOR + 0.61, z1 - 2.05, 7.3, 1.24, 4.12, MARBLE, "LookTileKingdom", 7)
	for h = 0.3, 0.9, 0.3 do
		b.tiled(0, FLOOR + h / 2 + 0.01, z1 - 4.05 - (1.2 - h) * 3 + 0.45, 7.24, h, 0.92, MARBLE, "LookTileKingdom", 7)
	end
	for _, e in ipairs({ -1, 1 }) do
		b.box(e * 10.55, FLOOR + 0.55, 4.6, 1.6, 1.1, 4.2, STONE, M.Limestone) -- клумба
		b.box(e * 10.55, FLOOR + 1.08, 4.6, 1.8, 0.16, 4.4, MARBLE, M.Marble)
	end
end

-- Турнирный лагерь: полосатый навес под потолком
function INTERIORS.Kingdom_Barracks(b, W, H, D)
	local x1, z1 = W / 2 - WALL, D / 2 - WALL
	local n = 12
	local w = 2 * x1 / n
	for i = 1, n do
		local x = -x1 + (i - 0.5) * w
		local color = i % 2 == 0 and rgb(236, 232, 220) or rgb(42, 104, 178)
		b.box(x, H - 0.7 - (i % 2) * 0.25, 0, w, 0.08, 2 * z1, color, M.Fabric)
		for _, e in ipairs({ -1, 1 }) do
			b.box(x, H - 1.25, e * (z1 - 0.08), w, 0.9, 0.08, color, M.Fabric)
		end
	end
end

------------------------------------------------------------------
-- Поставить и убрать
------------------------------------------------------------------
local drawn = {} -- дом -> { facade = { look, undo }, interior = { ... } }
local wanted = {} -- дом -> { facade = look }: просили, но модели ещё не приехали

local function houseName(look)
	return "Look_House_" .. look
end

local function extraOf(look)
	return Looks.Extra[Looks.id("facade", string.match(look, "^(%a+)_(%a+)$"))]
end

-- Модели, без которых вариант не нарисовать; nil — ещё не приехали
local function modelsOf(part, look)
	local names, list = {}, {}
	if part == "facade" then
		names[houseName(look)] = true
		for name in pairs(extraOf(look).parts or {}) do
			names[name] = true
		end
	else
		for _, it in ipairs(Rooms.List[look].items) do
			names[it[1]] = true
		end
	end
	for name in pairs(names) do
		local m = stock(name)
		if not m then
			return nil
		end
		table.insert(list, m)
	end
	return list
end

-- Адреса картинок комнаты: ковёр, окна, пол
local function picturesOf(part, look)
	local out = {}
	if part == "interior" then
		local race = string.match(look, "^%a+")
		local names = { "LookRug" .. look, look == "Kingdom_Tavern" and "LookWindowHunter" or "LookWindow" .. race }
		if look == "Kingdom_Citadel" then
			names = { names[2], "LookFloorKingdom", "LookTileKingdom" }
		end
		for _, n in ipairs(names) do
			table.insert(out, Pictures[n])
		end
	end
	return out
end

-- Сетки и картинки должны не только скачаться, но и попасть на видеокарту, иначе комната пару секунд стоит белой:
-- PreloadAsync возвращается раньше. Поэтому сначала маленькие почти прозрачные копии WARM секунд и не меньше FRAMES кадров
-- висят прямо перед камерой: то, что за спиной или за стеной, видеокарта не готовит (облик поставили без примерки,
-- Studio, 365b706d). Только потом старое меняется на новое. Дольше PATIENCE не ждём
local PATIENCE, WARM, FRAMES, NEAR, TINY = 14, 2.8, 45, 3, 0.8 -- за 1,6 с часы и зеркало «Лунного бала» на слабом ПК ещё стояли белыми (Studio, d531f8d3)
local pictures = {} -- "facade_Раса_Дом" -> true, когда готовы; число — когда начали
-- going() — нужен ли ещё прогрев. Возвращает, дошёл ли он до конца
local function warm(list, images, going)
	local folder = Instance.new("Folder")
	folder.Name = "LookWarm"
	local shown = {}
	for _, m in ipairs(list) do
		local copy = m:Clone()
		for _, d in ipairs(copy:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored, d.CanCollide, d.CanQuery, d.CanTouch, d.CastShadow = true, false, false, false, false
				d.Transparency = 0.98
			end
		end
		local s = copy:GetExtentsSize()
		copy:ScaleTo(copy:GetScale() * TINY / math.max(s.X, s.Y, s.Z, 0.1))
		copy.Parent = folder
		table.insert(shown, copy)
	end
	for i, id in ipairs(images) do
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Size, p.Transparency = Vector3.new(TINY, TINY, 0.05), 1
		local d = Instance.new("Decal")
		d.Face, d.Texture, d.Transparency = Enum.NormalId.Back, id, 0.98 -- лицом к камере
		d.Parent = p
		p.Parent = folder
		table.insert(shown, p)
	end
	folder.Parent = workspace
	local time, frames = 0, 0
	while going() and (time < WARM or frames < FRAMES) do
		local eye = workspace.CurrentCamera and workspace.CurrentCamera.CFrame or CFrame.identity
		for i, copy in ipairs(shown) do
			copy:PivotTo(eye * CFrame.new(((i - 1) % 4 - 1.5) * 0.5, -0.3, -NEAR))
		end
		time += task.wait() or WARM
		frames += 1
	end
	folder:Destroy()
	return going()
end

local function ready(part, look, house)
	local key = part .. "_" .. look
	if pictures[key] == true then
		return modelsOf(part, look) ~= nil
	end
	local list = modelsOf(part, look)
	if not list then
		return false
	end
	if not pictures[key] then
		pictures[key] = os.clock()
		task.spawn(function()
			-- вышел из замка: копии перед камерой больше не нужны, при новом входе прогреем снова (отчёт dot 452)
			local me = game:GetService("Players").LocalPlayer
			local home = me and me:GetAttribute("InHomeBase")
			local function going()
				return not home or me:GetAttribute("InHomeBase") == home
			end
			local images = picturesOf(part, look)
			local all = table.clone(list)
			table.move(images, 1, #images, #all + 1, all)
			pcall(ContentProvider.PreloadAsync, ContentProvider, all)
			local ok, done = true, going()
			if done then
				ok, done = pcall(warm, list, images, going)
			end
			pictures[key] = (done or not ok) and true or nil
		end)
	end
	return pictures[key] == true or pictures[key] ~= nil and os.clock() - pictures[key] > PATIENCE
end

-- Сделать деталь твёрдой, но не прямо в герое: он стоял под навесом, а стена вернулась в него (отчёт dot 429)
local Players = game:GetService("Players")
local function heroIn(p)
	local character = Players.LocalPlayer and Players.LocalPlayer.Character
	local root = character and character.PrimaryPart
	if not root then
		return false
	end
	-- по росту: от голеней до макушки. Пол под ногами не считаем, иначе он не стал бы твёрдым (отчёт dot 457).
	-- До пола у обычного героя 3, у низкого меньше (отчёт dot 466)
	local human = character:FindFirstChildOfClass("Humanoid")
	local feet = 3
	if human and human.RigType == Enum.HumanoidRigType.R15 and human.HipHeight > 0 then
		feet = human.HipHeight + root.Size.Y / 2
	end
	local low = math.min(1.5 - feet, 0)
	local h = p.Size / 2
	for _, up in ipairs({ low, low / 2, 0, 1.5 }) do
		local at = p.CFrame:PointToObjectSpace(root.Position + Vector3.new(0, up, 0))
		if math.abs(at.X) < h.X + 1.4 and math.abs(at.Y) < h.Y + 1 and math.abs(at.Z) < h.Z + 1.4 then -- герой шириной 2,6
			return true
		end
	end
	return false
end
local waiting = setmetatable({}, { __mode = "k" }) -- деталь -> ждёт, пока герой отойдёт
local function harden(p)
	if not heroIn(p) then
		p.CanCollide = true
		return
	end
	local mark = {}
	waiting[p], p.CanCollide = mark, false
	task.spawn(function()
		repeat
			task.wait(0.2)
			if waiting[p] ~= mark or not p:IsDescendantOf(workspace) then
				return -- деталь снова спрятали или дома уже нет
			end
		until not heroIn(p)
		waiting[p], p.CanCollide = nil, true
	end)
end

-- Спрятать деталь и вернуть, как было
local function hide(p, undo)
	if p:IsA("BasePart") then
		local t, c = p.Transparency, p.CanCollide or waiting[p] ~= nil
		waiting[p] = nil
		if p:GetAttribute("LookWas") == nil then
			p:SetAttribute("LookWas", t) -- копии для карточки редактора (LookDraw.sample)
		end
		p.Transparency, p.CanCollide = 1, false
		table.insert(undo, function()
			if p.Parent then
				p.Transparency = t
				if c then
					harden(p)
				end
				p:SetAttribute("LookWas", nil)
			end
		end)
	elseif p:IsA("Light") or p:IsA("ParticleEmitter") then
		-- не Enabled: им распоряжается LiteMode, и при смене графики спрятанные лампы загорались
		local home = p.Parent
		p.Parent = nil
		table.insert(undo, function()
			if home and home.Parent then
				p.Parent = home
			else
				p:Destroy() -- дом выгрузился без неё
			end
		end)
	end
end

local function hideAll(root, undo)
	hide(root, undo)
	for _, d in ipairs(root:GetDescendants()) do
		hide(d, undo)
	end
end

-- Деталь ковра комнаты: тонкая, из ткани, на полу
local function isRug(p)
	return p.Name ~= "Wall" and p.Material == M.Fabric and p.Size.Y < 0.12
end

-- Спрятать детали комнаты, для которых test даёт true: её ковёр, полотнища
local function hider(house, undo)
	return function(test)
		for _, p in ipairs(house.Interior:GetDescendants()) do
			if p:IsA("BasePart") and p.Transparency < 1 and test(p) then
				hide(p, undo)
			end
		end
	end
end

-- Расписные окна: в стенах комнаты сквозные проёмы, в каждом невидимая твёрдая деталь Glass
local SILL = { Kingdom = rgb(196, 180, 152), Midnight = rgb(58, 54, 70), Temple = rgb(126, 34, 28), Pirates = rgb(84, 56, 34) }
local function windows(b, house, race)
	for _, g in ipairs(house.Interior:GetDescendants()) do
		if g:IsA("BasePart") and g.Name == "Glass" then
			local at = b.frame:ToObjectSpace(g.CFrame)
			local s = g.Size
			local along = math.abs(at.RightVector.X) > 0.7 -- оси детали совпадают с осями комнаты или повёрнуты на 90
			local sx, sz = along and s.X or s.Z, along and s.Z or s.X
			local back = sx > sz
			local out = back and Vector3.new(0, 0, at.Z > 0 and -1 or 1) or Vector3.new(at.X > 0 and -1 or 1, 0, 0)
			b.window(at.Position + out * (WALL / 2 + 0.06), out, math.max(sx, sz) + 0.5, s.Y + 0.6, "LookWindow" .. race, SILL[race])
		end
	end
end

local function furnish(b, look, size)
	local room = Rooms.List[look]
	for _, it in ipairs(room.items) do
		local name, s = it[1], it[5]
		local dims = Rooms.Size[name]
		local cf = CFrame.new(it[2], it[7] or FLOOR, it[3]) * CFrame.Angles(0, math.rad(it[4]), 0)
		local m = stock(name):Clone()
		if name == "Look_Kingdom_RoseColumn" then
			s = math.min(1, (size.Y - 0.9) / dims[2]) -- до потолка, но не выше
		end
		m:ScaleTo(s)
		m:PivotTo(b.frame * cf)
		m.Parent = b.folder
		if it[6] then
			b.body(cf * CFrame.new(0, dims[2] * s / 2, 0), Vector3.new(dims[1] * 0.9, dims[2], dims[3] * 0.9) * s)
		end
	end
	for _, r in ipairs(room.rugs or {}) do
		b.mat(r[1], FLOOR + 0.05, r[2], r[3], r[4], "LookRug" .. look, rgb(60, 44, 34))
	end
	for _, c in ipairs(room.scatter or {}) do
		for i = 1, c[5] do -- лепестки и монеты по спирали
			local a, r = i * 2.4, math.sqrt((i - 0.3) / c[5])
			b.disc(c[1] + math.cos(a) * r * c[3] / 2, FLOOR + 0.12 + (i % 3) * 0.015, c[2] + math.sin(a) * r * c[4] / 2, c[6], rgb(c[7][1], c[7][2], c[7][3]), M[c[8]])
		end
	end
	for _, l in ipairs(room.lights or {}) do
		lamp(b, l)
	end
	for _, f in ipairs(room.fires or {}) do
		fire(b, f[1], f[2], f[3], f[4])
	end
end

local function clear(house, part)
	local st = drawn[house]
	if st and st[part] then
		local undo = st[part].undo
		for i = #undo, 1, -1 do -- с конца: деталь могли поменять дважды
			undo[i]()
		end
		st[part] = nil
	end
end

local function want(house, part, look)
	local w = wanted[house] or {}
	w[part] = look
	wanted[house] = next(w) and w or nil
end

-- Что нарисовано сейчас
function LookDraw.now(house, part)
	return drawn[house] and drawn[house][part] and drawn[house][part].look or nil
end

-- Что просили показать, даже если модели ещё едут
function LookDraw.asked(house, part)
	return wanted[house] and wanted[house][part] or LookDraw.now(house, part)
end

local function draw(house, part, look)
	local undo = {}
	local folder = Instance.new("Folder")
	folder.Name = "Look_" .. part
	table.insert(undo, function()
		folder:Destroy()
	end)
	if part == "facade" then
		local frame, hd = house:GetAttribute("LookFrame"), house:FindFirstChild("HD")
		if typeof(frame) ~= "CFrame" or not hd then
			return
		end
		hideAll(hd, undo)
		local m = stock(houseName(look)):Clone()
		local shift = extraOf(look).shift or { 0, 0 }
		local front = frame * CFrame.Angles(0, math.pi, 0) -- перед модели в -Z, а у LookFrame наружу +Z
		m:PivotTo(front * CFrame.new(shift[1], 0, shift[2]))
		m.Parent = folder
		if HOUSES[look] then
			HOUSES[look](brush(folder, front), function(ladder, extra)
				-- стены и скаты обычного дома больше не твёрдые: у этого облика свои (LookHouses). ladder — и лестницу на крышу,
				-- extra(место в рамке дома) — какие ещё детали
				for _, p in ipairs(house:GetDescendants()) do
					if p:GetAttribute("HouseShell") or ladder and p.Name == "Ladder"
						or extra and p:IsA("BasePart") and not p:IsDescendantOf(hd) and extra(front:PointToObjectSpace(p.Position)) then
						hide(p, undo)
					end
				end
			end)
		end
	else
		local frame, size = house:GetAttribute("InteriorFrame"), house:GetAttribute("InteriorSize")
		local interior = house:FindFirstChild("Interior")
		if typeof(frame) ~= "CFrame" or typeof(size) ~= "Vector3" or not interior then
			return
		end
		for _, d in ipairs(interior:GetDescendants()) do
			if d:GetAttribute("Furn") then
				hideAll(d, undo)
			end
		end
		local b, hidden = brush(folder, frame), hider(house, undo)
		hidden(isRug)
		if INTERIORS[look] then
			INTERIORS[look](b, size.X, size.Y, size.Z, hidden)
		end
		if look ~= "Kingdom_Tavern" then -- там брёвна закрыли стены, окна у них свои
			windows(b, house, string.match(look, "^%a+"))
		end
		furnish(b, look, size)
	end
	folder.Parent = house
	drawn[house] = drawn[house] or {}
	drawn[house][part] = { look = look, undo = undo }
	for _, p in ipairs(folder:GetDescendants()) do
		if p:IsA("BasePart") and p.CanCollide then
			harden(p) -- после folder.Parent: до него в деталь не упереться
		end
	end
	return true
end

function LookDraw.set(house, part, look)
	if part == "interior" and look and not Rooms.List[look] then
		look = nil
	end
	if LookDraw.asked(house, part) == look then
		return
	end
	clear(house, part)
	want(house, part, nil)
	if not look then
		return
	end
	if ready(part, look, house) and draw(house, part, look) then
		return
	end
	want(house, part, look)
	task.spawn(function() -- модели едут: ждём, пока просьба не изменилась или дом не убрали, пусть и дольше минуты
		local tries = 0
		while true do
			tries += 1
			task.wait(tries <= 240 and 0.25 or 1)
			if not wanted[house] or wanted[house][part] ~= look or not house:IsDescendantOf(workspace) then
				return
			end
			if ready(part, look, house) and draw(house, part, look) then
				want(house, part, nil)
				return
			end
		end
	end)
end

-- Прогреть варианты здания заранее, пока на него смотрят: тогда примерка появляется сразу
function LookDraw.prepare(house)
	local race, building = string.match(tostring(house:GetAttribute("Look")), "^(%a+)_(%a+)$")
	for _, part in ipairs(Looks.PARTS) do
		if race and Looks.Extra[Looks.id(part, race, building)] then
			ready(part, race .. "_" .. building, house)
		end
	end
end

-- Доехали ли с сервера все детали обычного дома или его комнаты (Architect пишет их число). Дольше SCANT не ждём
local SCANT = 12
local asked = { HD = setmetatable({}, { __mode = "k" }), Interior = setmetatable({}, { __mode = "k" }) } -- дом -> когда карточку попросили впервые
local function whole(house, name)
	local n = 0
	for _, d in ipairs(house[name]:GetDescendants()) do
		n += d:IsA("BasePart") and 1 or 0
	end
	local since = asked[name]
	since[house] = since[house] or os.clock()
	return n >= (house:GetAttribute(name .. "Parts") or 0) or os.clock() - since[house] > SCANT
end

-- Копия для карточки редактора: дом целиком или главный предмет комнаты. look — вариант, nil — обычный вид.
-- Подошва в нуле, лицом в -Z, атрибут Box. nil — модель ещё не приехала
local NOT_SHOWN = { "Light", "ParticleEmitter", "Decal", "SurfaceGui", "BillboardGui", "ProximityPrompt", "LuaSourceContainer" }
function LookDraw.sample(house, part, look)
	local names, out = {}, Instance.new("Model")
	local function take(from, base) -- видимые детали from в рамке base
		for _, d in ipairs(from:GetDescendants()) do
			local t = d:IsA("BasePart") and (d:GetAttribute("LookWas") or d.Transparency)
			if t and t < 0.95 then
				local p = d:Clone()
				for _, c in ipairs(p:GetDescendants()) do
					for _, class in ipairs(NOT_SHOWN) do
						if c:IsA(class) then
							c:Destroy()
							break
						end
					end
				end
				p.Transparency, p.LocalTransparencyModifier, p.Anchored = t, 0, true
				p.CFrame = base:ToObjectSpace(d.CFrame)
				p.Parent = out
			end
		end
	end
	if look then
		if not modelsOf(part, look) then
			return nil
		end
		names[1] = part == "facade" and houseName(look) or Rooms.showpiece(part, string.match(look, "^(%a+)_(%a+)$"))
		take(stock(names[1]), stock(names[1]):GetPivot())
		if part == "facade" then
			local extra = extraOf(look)
			local shift = extra.shift or { 0, 0 }
			for name, size in pairs(extra.parts or {}) do
				local m, at = stock(name), size.at
				take(m, m:GetPivot() * CFrame.new(at[1] - shift[1], at[2] - size[2] / 2, at[3] - shift[2]):Inverse())
			end
		end
	elseif part == "facade" then
		local hd, frame = house:FindFirstChild("HD"), house:GetAttribute("LookFrame")
		if not hd or typeof(frame) ~= "CFrame" or not whole(house, "HD") then
			return nil
		end
		take(hd, frame * CFrame.Angles(0, math.pi, 0))
	elseif not house:FindFirstChild("Interior") or not whole(house, "Interior") then
		return nil
	else -- самый большой предмет обычной комнаты
		local best, volume = nil, 0
		for _, d in ipairs(house.Interior:GetDescendants()) do
			if d:IsA("Model") and d:GetAttribute("Furn") then
				local s = d:GetExtentsSize()
				if s.X * s.Y * s.Z > volume then
					best, volume = d, s.X * s.Y * s.Z
				end
			end
		end
		if not best then
			return nil
		end
		take(best, best:GetPivot())
	end
	local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, p in ipairs(out:GetChildren()) do
		local c, s = p.CFrame, p.Size / 2
		local r = Vector3.new(math.abs(c.XVector.X) * s.X + math.abs(c.YVector.X) * s.Y + math.abs(c.ZVector.X) * s.Z,
			math.abs(c.XVector.Y) * s.X + math.abs(c.YVector.Y) * s.Y + math.abs(c.ZVector.Y) * s.Z,
			math.abs(c.XVector.Z) * s.X + math.abs(c.YVector.Z) * s.Y + math.abs(c.ZVector.Z) * s.Z)
		lo, hi = lo:Min(c.Position - r), hi:Max(c.Position + r)
	end
	if hi.X < lo.X then
		return nil
	end
	local foot = Vector3.new((lo.X + hi.X) / 2, lo.Y, (lo.Z + hi.Z) / 2)
	for _, p in ipairs(out:GetChildren()) do
		p.CFrame -= foot
	end
	out:SetAttribute("Box", hi - lo)
	return out
end

-- Дом убрали или он выгрузился: запись о нём больше не нужна
function LookDraw.forget(house)
	wanted[house] = nil
	clear(house, "facade")
	clear(house, "interior")
	drawn[house] = nil
end

return LookDraw
