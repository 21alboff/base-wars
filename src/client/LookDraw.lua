-- ModuleScript "LookDraw" -> StarterPlayerScripts.Client
-- Рисует дополнительные облики зданий своей базы: украшения фасада и отделку комнаты. Всё из простых деталей без
-- столкновений и только на этом клиенте. Дом помечает сервер (HDModels.lookAt): LookFrame — середина подошвы, +Z наружу.
--   LookDraw.set(house, "facade", "Kingdom_Tavern" или nil)  — nil возвращает обычный вид
--   LookDraw.set(house, "interior", ...)
-- Крышу и ставни перекрашивает картинка: ReplicatedStorage.LookSkins["Раса"] (SurfaceAppearance). Нет её — цвет прежний.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LookDraw = {}

local M = Enum.Material
local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end
local GOLD, WOOD, PANEL, CREAM = rgb(219, 158, 51), rgb(56, 33, 23), rgb(87, 48, 31), rgb(245, 232, 199)
local TEAL, TEAL_DARK, TEAL_LIGHT = rgb(18, 107, 97), rgb(12, 66, 62), rgb(33, 143, 128)
local LEAF, ROSE, ROSE_LIGHT, FLAME = rgb(51, 107, 41), rgb(224, 77, 107), rgb(250, 204, 199), rgb(255, 205, 110)

------------------------------------------------------------------
-- Кисти. Рамка: x вдоль фасада, y вверх, +z наружу (у комнаты — к двери)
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
	function b.box(x, y, z, sx, sy, sz, color, material, rz, ry)
		return put(Vector3.new(sx, sy, sz), CFrame.new(x, y, z) * CFrame.Angles(0, math.rad(ry or 0), 0) * CFrame.Angles(0, 0, math.rad(rz or 0)),
			color, material)
	end
	function b.ball(x, y, z, d, color, material)
		return put(Vector3.new(d, d, d), CFrame.new(x, y, z), color, material, Enum.PartType.Ball)
	end
	return b
end

-- Верёвка с флажками от a до c, провисает на sag
local function bunting(b, a, c, sag, n, colors)
	local pts = {}
	for i = 0, n do
		local t = i / n
		pts[i] = a:Lerp(c, t) - Vector3.new(0, sag * 4 * t * (1 - t), 0)
	end
	for i = 1, n do
		local d, mid = pts[i] - pts[i - 1], (pts[i] + pts[i - 1]) / 2
		local ang = math.deg(math.atan2(d.Y, d.X))
		b.box(mid.X, mid.Y, mid.Z, d.Magnitude + 0.03, 0.09, 0.09, CREAM, M.Fabric, ang)
		local w = d.Magnitude * 0.8
		for q = 0, 2 do -- флажок сужается к низу
			b.box(mid.X, mid.Y - 0.2 - q * 0.33, mid.Z, w * (1 - q * 0.33), 0.33, 0.06, colors[(i - 1) % #colors + 1], M.Fabric, ang)
		end
	end
end

local function banner(b, x, y, z, cloth)
	b.box(x, y, z, 1.75, 5, 0.1, GOLD, M.Fabric)
	b.box(x, y, z + 0.06, 1.45, 4.75, 0.1, cloth, M.Fabric)
	b.box(x, y + 2.65, z + 0.1, 2.3, 0.22, 0.22, GOLD, M.Metal)
	b.box(x, y + 0.4, z + 0.14, 0.8, 0.8, 0.08, GOLD, M.Metal, 45)
	b.box(x, y + 0.4, z + 0.18, 0.42, 0.42, 0.08, CREAM, M.Fabric, 45)
	b.box(x, y - 2.58, z, 1.1, 1.1, 0.09, cloth, M.Fabric, 45)
end

local function topiary(b, x, z)
	b.box(x, 0.95, z, 1.5, 1.5, 1.5, CREAM, M.Marble)
	b.box(x, 1.75, z, 1.75, 0.25, 1.75, GOLD, M.Metal)
	b.box(x, 2.6, z, 0.2, 1.6, 0.2, WOOD, M.Wood)
	b.ball(x, 3.2, z, 1.9, LEAF, M.Grass)
	b.ball(x, 4.65, z, 1.25, LEAF, M.Grass)
end

-- Розы вокруг арки двери: середина (0, y), радиус r, столбы до земли
local function roses(b, y, r, z, rng)
	local function leaf(x, ly)
		b.ball(x, ly, z + rng:NextNumber(0, 0.35), 0.82, rgb(rng:NextInteger(41, 64), rng:NextInteger(92, 128), 36), M.Grass)
	end
	local n = 0
	local function flower(x, fy)
		n += 1
		b.ball(x + rng:NextNumber(-0.2, 0.2), fy + rng:NextNumber(-0.2, 0.2), z + 0.5, 0.48, n % 2 == 0 and ROSE or ROSE_LIGHT, M.Fabric)
	end
	for i = 0, 27 do
		local a = i / 27 * math.pi
		local k = r + rng:NextNumber(-0.2, 0.22)
		local x, ly = math.cos(a) * k, y + math.sin(a) * k
		leaf(x, ly)
		if i % 2 == 1 then
			flower(x, ly)
		end
	end
	for _, e in ipairs({ -1, 1 }) do
		for i = 0, 8 do
			local ly = 0.8 + i * (y - 0.8) / 9
			leaf(e * r + rng:NextNumber(-0.18, 0.18), ly)
			if i % 2 == 0 then
				flower(e * r, ly)
			end
		end
	end
end

local FACADES = {}
-- Харчевня Королевства: бирюзовая крыша (картинка), знамёна между окнами, флажки, розы у входа, флюгер
function FACADES.Kingdom_Tavern(b, size)
	local rng = Random.new(4)
	for _, x in ipairs({ -2.85, 2.85 }) do
		banner(b, x, 13.2, 9.05, TEAL)
	end
	local flags = { TEAL, CREAM, GOLD }
	bunting(b, Vector3.new(-9, 10.2, 9.35), Vector3.new(9, 10.2, 9.35), 1.25, 19, flags)
	bunting(b, Vector3.new(-4.6, 20.6, 9.3), Vector3.new(4.6, 20.6, 9.3), 0.8, 10, flags)
	b.box(0, size.Y + 1.6, 8.9, 0.22, 4, 0.22, GOLD, M.Metal)
	b.ball(0, size.Y + 3.7, 8.9, 0.7, GOLD, M.Metal)
	for q = 0, 5 do
		b.box(0.35 + q * 0.5, size.Y + 2.6, 8.9, 0.52, 1.5 - q * 0.24, 0.08, q < 4 and TEAL or GOLD, M.Fabric)
	end
	roses(b, 5, 3.05, 7.75, rng)
	for _, e in ipairs({ -1, 1 }) do
		topiary(b, e * 4.7, 9.3)
	end
end

------------------------------------------------------------------
-- Комнаты. W, H, D — размер комнаты, дверь в +Z
------------------------------------------------------------------
local WALL = 0.5 -- толщина стен комнаты (HDModels, Interior.Wall)
local FLOOR = 0.3

-- Окна комнаты стоят рядом: по одному на каждые 9 стадов стены, ширина 2,8, от 3,2 до 7,2 (HDModels.room)
local function windows(L)
	local n, out = math.max(1, math.floor(L / 9)), {}
	for i = 1, n do
		table.insert(out, -L / 2 + L * (i - 0.5) / n)
	end
	return out
end

local INTERIORS = {}
-- Изумрудный зал: пол в клетку, тёмные панели с золотой рейкой, бирюзовые стены и шторы, люстра, гирлянда
function INTERIORS.Kingdom_Tavern(b, W, H, D, paint)
	paint("Wall", rgb(33, 102, 94), M.Fabric)
	paint("Floor", rgb(230, 219, 194), M.Marble)
	paint("Lamp", rgb(255, 214, 150), M.Neon, 1) -- квадратную лампу заменяет люстра
	local x1, z1 = W / 2 - WALL, D / 2 - WALL
	-- тёмные клетки поверх светлого пола
	local nx, nz = math.floor(2 * x1 / 1.3 + 0.5), math.floor(2 * z1 / 1.3 + 0.5)
	local cx, cz = 2 * x1 / nx, 2 * z1 / nz
	for i = 0, nx - 1 do
		for j = 0, nz - 1 do
			if (i + j) % 2 == 0 then
				b.box(-x1 + (i + 0.5) * cx, FLOOR + 0.01, -z1 + (j + 0.5) * cz, cx, 0.05, cz, TEAL_DARK, M.Marble)
			end
		end
	end
	-- side: "back" или ±1 (боковая стена). u вдоль стены, off от стены в комнату
	local function wall(L, place)
		local function board(u, y, off, su, sy, sd, color, material)
			local x, z, along = place(u, off)
			b.box(x, y, z, along and su or sd, sy, along and sd or su, color, material)
		end
		board(0, 1.7, 0.07, L, 2.8, 0.14, WOOD, M.Wood)
		local n = math.max(1, math.floor(L / 1.6 + 0.5))
		for q = 1, n do
			board(-L / 2 + L * (q - 0.5) / n, 1.75, 0.17, L / n * 0.7, 1.8, 0.06, PANEL, M.Wood)
		end
		board(0, 3.12, 0.12, L, 0.16, 0.26, GOLD, M.Metal)
		board(0, H - 0.75, 0.1, L, 0.16, 0.2, GOLD, M.Metal)
		for _, u in ipairs(windows(L + 2 * WALL)) do
			for _, e in ipairs({ -1, 1 }) do
				for q = 0, 2 do -- складки шторы
					board(u + e * (1.65 - q * 0.26), 5.35, 0.2 + (q % 2) * 0.08, 0.28, 4.2, 0.2, q % 2 == 0 and TEAL_LIGHT or TEAL, M.Fabric)
				end
				board(u + e * 1.4, 4.7, 0.26, 0.92, 0.16, 0.34, GOLD, M.Metal)
			end
			board(u, 7.45, 0.24, 4, 0.5, 0.34, TEAL, M.Fabric)
			board(u, 7.75, 0.24, 4.3, 0.12, 0.4, GOLD, M.Metal)
		end
	end
	wall(2 * x1, function(u, off)
		return u, -z1 + off, true
	end)
	for _, e in ipairs({ -1, 1 }) do
		wall(2 * z1, function(u, off)
			return e * (x1 - off), u, false
		end)
	end
	-- ковёр у входа вместо красного: прежний прячет paint
	paint("Rug", nil, nil, 1)
	b.box(0, FLOOR + 0.06, D / 2 - 4.2, 3.4, 0.06, 5, GOLD, M.Fabric)
	b.box(0, FLOOR + 0.08, D / 2 - 4.2, 3, 0.06, 4.6, TEAL, M.Fabric)
	b.box(0, FLOOR + 0.1, D / 2 - 4.2, 1.1, 0.06, 1.1, GOLD, M.Fabric, 0, 45)
	-- люстра
	local y = H - 1.5
	b.box(0, H - 0.75, 0, 0.1, 1.5, 0.1, GOLD, M.Metal)
	b.ball(0, y - 0.05, 0, 0.4, GOLD, M.Metal)
	for q = 0, 7 do
		local a = q / 8 * 2 * math.pi
		local x, z = 1.15 * math.cos(a), 1.15 * math.sin(a)
		b.box(x, y, z, 0.94, 0.16, 0.16, GOLD, M.Metal, 0, 90 - math.deg(a))
		b.box(x, y + 0.23, z, 0.16, 0.36, 0.16, CREAM, M.SmoothPlastic)
		b.ball(x, y + 0.5, z, 0.17, FLAME, M.Neon)
		if q % 2 == 0 then
			b.box(x / 2, y, z / 2, 1.1, 0.1, 0.1, GOLD, M.Metal, 0, -math.deg(a))
		end
	end
	-- гирлянда из листьев под потолком у задней стены
	local rng = Random.new(9)
	for _, e in ipairs({ -1, 1 }) do
		for i = 0, 15 do
			local t = i / 15
			local ly = H - 1.05 - 3 * t * (1 - t)
			b.ball(e * x1 * t, ly, -z1 + 0.35, 0.42, rgb(rng:NextInteger(41, 61), rng:NextInteger(97, 128), 38), M.Grass)
			if i % 3 == 1 then
				b.ball(e * x1 * t, ly - 0.24, -z1 + 0.6, 0.17, FLAME, M.Neon)
			end
		end
	end
end

------------------------------------------------------------------
-- Поставить и убрать
------------------------------------------------------------------
local drawn = {} -- дом -> { facade = { look, undo }, interior = { ... } }

local function skin(house, race, undo)
	local store = ReplicatedStorage:FindFirstChild("LookSkins")
	local new = store and store:FindFirstChild(race)
	local hd = house:FindFirstChild("HD")
	if not new or not hd then
		return
	end
	for _, d in ipairs(hd:GetDescendants()) do
		if d:IsA("MeshPart") then
			local old = d:FindFirstChildOfClass("SurfaceAppearance")
			local mine = new:Clone()
			if old then
				old.Parent = nil
			end
			mine.Parent = d
			table.insert(undo, function()
				mine:Destroy()
				if old and d.Parent then
					old.Parent = d
				end
			end)
		end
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

local function clear(house, part)
	local st = drawn[house]
	if st and st[part] then
		local undo = st[part].undo
		for i = #undo, 1, -1 do -- с конца: деталь могли перекрасить дважды
			undo[i]()
		end
		st[part] = nil
	end
end

-- Что нарисовано сейчас
function LookDraw.now(house, part)
	return drawn[house] and drawn[house][part] and drawn[house][part].look or nil
end

function LookDraw.set(house, part, look)
	if LookDraw.now(house, part) == look then
		return
	end
	clear(house, part)
	local make = look and (part == "facade" and FACADES or INTERIORS)[look]
	if not make then
		return
	end
	local undo = {}
	local folder = Instance.new("Folder")
	folder.Name = "Look_" .. part
	table.insert(undo, function()
		folder:Destroy()
	end)
	if part == "facade" then
		local frame, size = house:GetAttribute("LookFrame"), house:GetAttribute("LookSize")
		if typeof(frame) ~= "CFrame" or typeof(size) ~= "Vector3" then
			return
		end
		skin(house, string.match(look, "^%a+"), undo)
		make(brush(folder, frame), size)
	else
		local frame, size = house:GetAttribute("InteriorFrame"), house:GetAttribute("InteriorSize")
		if typeof(frame) ~= "CFrame" or typeof(size) ~= "Vector3" then
			return
		end
		make(brush(folder, frame * CFrame.Angles(0, math.pi, 0)), size.X, size.Y, size.Z, painter(house, undo))
	end
	folder.Parent = house
	drawn[house] = drawn[house] or {}
	drawn[house][part] = { look = look, undo = undo }
end

-- Дом убрали или он выгрузился: запись о нём больше не нужна
function LookDraw.forget(house)
	clear(house, "facade")
	clear(house, "interior")
	drawn[house] = nil
end

return LookDraw
