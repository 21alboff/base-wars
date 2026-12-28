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

local LookDraw = {}

local M = Enum.Material
local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end
local GOLD, WOOD, DARK = rgb(200, 150, 60), rgb(74, 48, 32), rgb(38, 26, 18)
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
	function b.point(x, y, z)
		local p = put(Vector3.new(0.2, 0.2, 0.2), CFrame.new(x, y, z), Color3.new(1, 1, 1))
		p.Transparency = 1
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

------------------------------------------------------------------
-- Отделка комнат. W, H, D — размер комнаты
------------------------------------------------------------------
local INTERIORS = {}

local LOGS = { rgb(132, 88, 56), rgb(120, 78, 48), rgb(143, 97, 62) }
-- Охотничий дом: стены из брёвен, свои окна (настоящие стоят посередине стен и закрыты брёвнами), балки под потолком
function INTERIORS.Kingdom_Tavern(b, W, H, D, paint)
	paint("Rug", nil, nil, 1)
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
		for _, u in ipairs(windows) do
			local function board(du, y, off, su, sy, sd, color, material)
				local x, z = place(u + du, off)
				b.box(x, y, z, along and su or sd, sy, along and sd or su, color, material)
			end
			board(0, 4.55, 0.02, 2, 2.75, 0.04, rgb(255, 226, 160), M.Neon)
			board(0, 4.55, 0.08, 0.13, 2.75, 0.1, DARK, M.Wood)
			board(0, 4.55, 0.08, 2, 0.13, 0.1, DARK, M.Wood)
			for _, e in ipairs({ -1, 1 }) do
				board(e, 4.55, 0.1, 0.18, 3, 0.2, WOOD, M.Wood)
				board(0, 4.55 + e * 1.42, 0.1, 2.2, 0.2, 0.24, WOOD, M.Wood)
			end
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
	b.box(0, FLOOR + 0.05, -3.4, 3.2, 0.06, 4, GOLD, M.Fabric)
	b.box(0, FLOOR + 0.07, -3.4, 2.8, 0.06, 3.6, rgb(112, 72, 48), M.Fabric)
end

local GRASS = rgb(86, 128, 58)
-- Королевский сад: газон между каменными дорожками
function INTERIORS.Kingdom_Citadel(b, W, H, D, paint)
	paint("Rug", nil, nil, 1)
	local x1, z1 = W / 2 - WALL, D / 2 - WALL
	local PATH = 1.9
	for _, e in ipairs({ -1, 1 }) do
		local wide = x1 - PATH
		b.box(e * (PATH + wide / 2), FLOOR + 0.04, (-z1 - 2.3) / 2, wide, 0.08, z1 - 2.3, GRASS, M.Grass) -- у входа
		local x0 = 5.4
		b.box(e * (x0 + x1) / 2, FLOOR + 0.04, (1.3 + z1) / 2, x1 - x0, 0.08, z1 - 1.3, GRASS, M.Grass) -- по бокам от трона
		b.box(e * (PATH + x0) / 2, FLOOR + 0.04, 1.75, x0 - PATH, 0.08, 0.9, GRASS, M.Grass)
		b.box(e * PATH, FLOOR + 0.07, (-z1 - 2.3) / 2, 0.3, 0.14, z1 - 2.3, rgb(196, 188, 168), M.Limestone) -- бордюр
	end
end

-- Турнирный лагерь: полосатый навес под потолком, песочная дорожка
function INTERIORS.Kingdom_Barracks(b, W, H, D, paint)
	paint("Rug", nil, nil, 1)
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
	b.box(0, FLOOR + 0.05, -2, 5.4, 0.06, 10.4, GOLD, M.Fabric)
	b.box(0, FLOOR + 0.07, -2, 5, 0.06, 10, rgb(188, 160, 112), M.Fabric)
end

-- Монастырская библиотека: синий ковёр с золотой каймой
function INTERIORS.Kingdom_Chapel(b, W, H, D, paint)
	paint("Rug", nil, nil, 1)
	b.box(0, FLOOR + 0.05, -2.3, 2.3, 0.06, 13, GOLD, M.Fabric)
	b.box(0, FLOOR + 0.07, -2.3, 1.9, 0.06, 12.6, rgb(44, 82, 142), M.Fabric)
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

-- Картинки моделей тоже должны загрузиться, иначе предмет пару секунд стоит серым. Дольше PATIENCE не ждём
local PATIENCE = 6
local pictures = {} -- "facade_Раса_Дом" -> true, когда загружены; число — когда начали
local function ready(part, look)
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
			pcall(ContentProvider.PreloadAsync, ContentProvider, list)
			pictures[key] = true
		end)
	end
	return pictures[key] == true or os.clock() - pictures[key] > PATIENCE
end

-- Спрятать деталь и вернуть, как было
local function hide(p, undo)
	if p:IsA("BasePart") then
		local t, c = p.Transparency, p.CanCollide
		p.Transparency, p.CanCollide = 1, false
		table.insert(undo, function()
			if p.Parent then
				p.Transparency, p.CanCollide = t, c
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

local function painter(house, undo)
	local room = house:FindFirstChild("Interior")
	return function(what, color, material, transparency)
		for _, p in ipairs(room and room:GetDescendants() or {}) do
			if p:IsA("BasePart") and (p.Name == what or (what == "Rug" and isRug(p))) then
				local c, m, t = p.Color, p.Material, p.Transparency
				p.Color, p.Material = color or c, material or m
				p.Transparency = transparency or t
				table.insert(undo, function()
					if p.Parent then
						p.Color, p.Material, p.Transparency = c, m, t
					end
				end)
			end
		end
	end
end

local function furnish(b, room, size)
	for _, it in ipairs(room.items) do
		local name, s = it[1], it[5]
		local dims = Rooms.Size[name]
		local cf = CFrame.new(it[2], it[7] or FLOOR, it[3]) * CFrame.Angles(0, math.rad(it[4]), 0)
		local m = stock(name):Clone()
		if name == "Look_Kingdom_IvyColumn" then
			s = math.min(1, (size.Y - 0.7) / dims[2]) -- до потолка, но не выше
		end
		m:ScaleTo(s)
		m:PivotTo(b.frame * cf)
		m.Parent = b.folder
		if it[6] then
			b.body(cf * CFrame.new(0, dims[2] * s / 2, 0), Vector3.new(dims[1] * 0.9, dims[2], dims[3] * 0.9) * s)
		end
	end
	for _, d in ipairs(room.decor or {}) do
		b.box(d[1], d[2], d[3], d[4], d[5], d[6], rgb(d[7][1], d[7][2], d[7][3]), M[d[8]])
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
			HOUSES[look](brush(folder, front))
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
		local b = brush(folder, frame)
		if INTERIORS[look] then
			INTERIORS[look](b, size.X, size.Y, size.Z, painter(house, undo))
		end
		if Rooms.List[look].decor then
			painter(house, undo)("Rug", nil, nil, 1)
		end
		furnish(b, Rooms.List[look], size)
	end
	folder.Parent = house
	drawn[house] = drawn[house] or {}
	drawn[house][part] = { look = look, undo = undo }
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
	if ready(part, look) then
		draw(house, part, look)
		return
	end
	want(house, part, look)
	task.spawn(function() -- модели едут: ждём, пока просьба не изменилась
		for _ = 1, 240 do
			task.wait(0.25)
			if not wanted[house] or wanted[house][part] ~= look then
				return
			end
			if ready(part, look) then
				want(house, part, nil)
				draw(house, part, look)
				return
			end
		end
		if wanted[house] and wanted[house][part] == look then
			want(house, part, nil) -- не приехали: в следующий раз попросят снова
		end
	end)
end

-- Дом убрали или он выгрузился: запись о нём больше не нужна
function LookDraw.forget(house)
	wanted[house] = nil
	clear(house, "facade")
	clear(house, "interior")
	drawn[house] = nil
end

return LookDraw
