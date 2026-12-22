-- Лобби — закрытый замок далеко за краем боевой карты (x = 1500). Здесь игроки появляются, выбирают
-- расу и режим, собирают группу; отсюда арки ведут на свою базу и в Коридор испытаний.
-- На поле боя из замка не выйти: стены высокие, ворота закрыты, поверх стен стоят невидимые преграды.
-- В бой героев переносит сервер (к алтарю), после матча — обратно сюда.
--
-- Схема (вид сверху, двор 112 × 112 стадов, центр в LobbyCastle.CENTER):
--      север: арка «Моя база» (z − 26)
--      центр: точка появления, фонтан
--      юг:    арка Коридора (z + 26)
--      восток: закрытые ворота с решёткой, за ними ничего нет
--      запад:  зоны «2 на 2» и «2 против 2 ботов» (большие круги)
--      восток, перед воротами: зоны «1 на 1» и «1 против бота» в ряд
--
-- Зона старта матча — светящийся круг на полу со щитом-вывеской. Встал в круг — на экране открывается
-- выбор замка, класса и кнопка «Найти бой» (клиент DraftUI сам видит, в какой зоне герой).
-- Каждая зона — деталь "LobbyZone" в папке Zones: атрибуты Mode (режим Shared.Modes) и Radius.

local LobbyCastle = {}

LobbyCastle.CENTER = Vector3.new(1500, 60, 0) -- пол двора на высоте 60
LobbyCastle.HALF = 56 -- половина стороны двора
LobbyCastle.WALL_H = 26

local STONE = Color3.fromRGB(150, 142, 128)
local STONE_DARK = Color3.fromRGB(112, 106, 96)
local FLOOR = Color3.fromRGB(128, 122, 110)
local GRASS = Color3.fromRGB(86, 128, 62)
local WOOD = Color3.fromRGB(96, 66, 40)
local IRON = Color3.fromRGB(58, 58, 62)
local BANNER = { Color3.fromRGB(60, 100, 210), Color3.fromRGB(196, 58, 50), Color3.fromRGB(214, 170, 60) }

local function part(parent, name, size, cf, color, material, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props or {}) do
		p[k] = v
	end
	p.Parent = parent
	return p
end

local function deco(p)
	p.CanCollide = false
	p.CanQuery = false
	p.CastShadow = false
	return p
end

-- Невидимая преграда до неба
local function barrier(parent, size, pos)
	return part(parent, "LobbyBarrier", size, CFrame.new(pos), STONE, nil, {
		Transparency = 1,
		CanQuery = false,
		CastShadow = false,
	})
end

-- Зоны старта: режим, центр (смещение от центра двора), радиус круга, цвет
LobbyCastle.ZONES = {
	{ mode = "team", offset = Vector3.new(-36, 0, -14), radius = 8, color = Color3.fromRGB(70, 120, 230) },
	{ mode = "teambot", offset = Vector3.new(-36, 0, 14), radius = 8, color = Color3.fromRGB(70, 190, 100) },
	{ mode = "duel", offset = Vector3.new(38, 0, -16), radius = 6, color = Color3.fromRGB(220, 90, 70) },
	{ mode = "bot", offset = Vector3.new(38, 0, 16), radius = 6, color = Color3.fromRGB(230, 180, 60) },
}

-- Пол двора, высота пола
function LobbyCastle.floorY()
	return LobbyCastle.CENTER.Y
end

-- Где стоят арки: «Моя база» на севере, Коридор на юге (оба лицом к центру)
function LobbyCastle.archSpot(which)
	local c = LobbyCastle.CENTER
	local dz = which == "trials" and 26 or -26
	local p = Vector3.new(c.X, c.Y, c.Z + dz)
	return CFrame.lookAt(p, Vector3.new(c.X, c.Y, c.Z))
end

function LobbyCastle.build(parent)
	local c = LobbyCastle.CENTER
	local H, WH = LobbyCastle.HALF, LobbyCastle.WALL_H
	local model = Instance.new("Model")
	model.Name = "LobbyCastle"

	-- основание под замком: скала, чтобы двор не висел в пустоте
	part(model, "Rock", Vector3.new(2 * H + 40, 30, 2 * H + 40), CFrame.new(c + Vector3.new(0, -15.5, 0)), STONE_DARK, Enum.Material.Rock)
	-- двор: мощёный, по углам газоны
	part(model, "Floor", Vector3.new(2 * H, 1, 2 * H), CFrame.new(c + Vector3.new(0, -0.5, 0)), FLOOR, Enum.Material.Cobblestone)
	for sx = -1, 1, 2 do
		for sz = -1, 1, 2 do
			deco(part(model, "Lawn", Vector3.new(30, 0.2, 30), CFrame.new(c + Vector3.new(sx * (H - 22), 0.1, sz * (H - 22))), GRASS, Enum.Material.Grass))
		end
	end

	-- стены с зубцами и дорожкой поверху
	local T = 6 -- толщина стены
	local function wallAlong(axis, sign)
		local len = 2 * H + 2 * T
		local size = axis == "x" and Vector3.new(len, WH, T) or Vector3.new(T, WH, len)
		local off = axis == "x" and Vector3.new(0, WH / 2, sign * (H + T / 2)) or Vector3.new(sign * (H + T / 2), WH / 2, 0)
		part(model, "Wall", size, CFrame.new(c + off), STONE, Enum.Material.Cobblestone)
		-- зубцы
		local n = 15
		for i = 0, n - 1 do
			local t = -len / 2 + (i + 0.5) * len / n
			local merlon = axis == "x" and Vector3.new(t, WH + 1.5, sign * (H + T - 1)) or Vector3.new(sign * (H + T - 1), WH + 1.5, t)
			part(model, "Merlon", Vector3.new(axis == "x" and 3.5 or 2, 3, axis == "x" and 2 or 3.5), CFrame.new(c + merlon), STONE, Enum.Material.Cobblestone)
		end
		-- невидимая преграда над стеной: перепрыгнуть нельзя
		local bsize = axis == "x" and Vector3.new(len, 400, 2) or Vector3.new(2, 400, len)
		local boff = axis == "x" and Vector3.new(0, WH + 200, sign * (H + T / 2)) or Vector3.new(sign * (H + T / 2), WH + 200, 0)
		barrier(model, bsize, c + boff)
	end
	wallAlong("x", -1)
	wallAlong("x", 1)
	wallAlong("z", -1)
	wallAlong("z", 1)

	-- угловые башни с конусными крышами
	for sx = -1, 1, 2 do
		for sz = -1, 1, 2 do
			local p = c + Vector3.new(sx * (H + T / 2), 0, sz * (H + T / 2))
			part(model, "Tower", Vector3.new(14, WH + 10, 14), CFrame.new(p + Vector3.new(0, (WH + 10) / 2, 0)), STONE_DARK, Enum.Material.Cobblestone)
			-- крыша ступенями из деталей: внешних мешей не нужно
			part(model, "TowerRoof", Vector3.new(16, 3, 16), CFrame.new(p + Vector3.new(0, WH + 11.5, 0)), Color3.fromRGB(150, 54, 44), Enum.Material.Slate)
			part(model, "TowerRoof", Vector3.new(11, 3, 11), CFrame.new(p + Vector3.new(0, WH + 14.5, 0)), Color3.fromRGB(150, 54, 44), Enum.Material.Slate)
			part(model, "TowerRoof", Vector3.new(6, 3, 6), CFrame.new(p + Vector3.new(0, WH + 17.5, 0)), Color3.fromRGB(150, 54, 44), Enum.Material.Slate)
			deco(part(model, "FlagPole", Vector3.new(0.4, 8, 0.4), CFrame.new(p + Vector3.new(0, WH + 23, 0)), WOOD, Enum.Material.Wood))
			deco(part(model, "Flag", Vector3.new(4, 2.4, 0.15), CFrame.new(p + Vector3.new(2, WH + 26.5, 0)),
				BANNER[(sx + sz + 4) % 3 + 1], Enum.Material.Fabric))
		end
	end

	-- закрытые ворота на востоке: арка, тяжёлые створки и решётка
	local gx = c.X + H + T / 2
	part(model, "GateArch", Vector3.new(T + 4, 6, 26), CFrame.new(gx, c.Y + 20, c.Z), STONE_DARK, Enum.Material.Cobblestone)
	for sz = -1, 1, 2 do
		part(model, "GatePillar", Vector3.new(T + 4, WH + 4, 5), CFrame.new(gx, c.Y + (WH + 4) / 2, c.Z + sz * 12), STONE_DARK, Enum.Material.Cobblestone)
		part(model, "GateDoor", Vector3.new(1.2, 17, 9.4), CFrame.new(gx - T / 2 - 0.8, c.Y + 8.5, c.Z + sz * 4.7), WOOD, Enum.Material.WoodPlanks)
	end
	for i = -4, 4 do
		deco(part(model, "Portcullis", Vector3.new(0.5, 17, 0.5), CFrame.new(gx - T / 2 - 1.8, c.Y + 8.5, c.Z + i * 2), IRON, Enum.Material.Metal))
	end
	for j = 1, 5 do
		deco(part(model, "Portcullis", Vector3.new(0.5, 0.5, 18), CFrame.new(gx - T / 2 - 1.8, c.Y + j * 3.2, c.Z), IRON, Enum.Material.Metal))
	end

	-- знамёна на внутренней стороне стен
	for i, z in ipairs({ -30, 30 }) do
		for _, sx in ipairs({ -1, 1 }) do
			deco(part(model, "Banner", Vector3.new(0.2, 12, 6), CFrame.new(c.X + sx * (H - 0.2), c.Y + 14, c.Z + z), BANNER[i], Enum.Material.Fabric))
		end
	end

	-- факелы по периметру
	for _, p in ipairs({ Vector3.new(-H + 1, 8, -20), Vector3.new(-H + 1, 8, 20), Vector3.new(H - 1, 8, -20), Vector3.new(H - 1, 8, 20),
		Vector3.new(-20, 8, -H + 1), Vector3.new(20, 8, -H + 1), Vector3.new(-20, 8, H - 1), Vector3.new(20, 8, H - 1) }) do
		deco(part(model, "TorchPost", Vector3.new(0.6, 2.4, 0.6), CFrame.new(c + p), WOOD, Enum.Material.Wood))
		local flame = deco(part(model, "TorchFlame", Vector3.new(0.9, 1, 0.9), CFrame.new(c + p + Vector3.new(0, 1.7, 0)),
			Color3.fromRGB(255, 170, 60), Enum.Material.Neon))
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 180, 100)
		light.Range = 14
		light.Brightness = 1.2
		light.Shadows = false
		light.Parent = flame
	end

	-- фонтан в центре двора (точка появления рядом, к западу)
	local fc = c + Vector3.new(12, 0, 0)
	part(model, "FountainRim", Vector3.new(14, 2, 14), CFrame.new(fc + Vector3.new(0, 1, 0)), STONE, Enum.Material.Cobblestone)
	deco(part(model, "FountainWater", Vector3.new(12, 0.4, 12), CFrame.new(fc + Vector3.new(0, 2, 0)),
		Color3.fromRGB(70, 140, 190), Enum.Material.Glass, { Transparency = 0.25 }))
	part(model, "FountainPillar", Vector3.new(2, 6, 2), CFrame.new(fc + Vector3.new(0, 4, 0)), STONE, Enum.Material.Marble)

	-- скамейки у фонтана
	for _, dz in ipairs({ -14, 14 }) do
		part(model, "Bench", Vector3.new(8, 1, 2.4), CFrame.new(fc + Vector3.new(0, 1.6, dz)), WOOD, Enum.Material.WoodPlanks)
		for _, dx in ipairs({ -3, 3 }) do
			part(model, "BenchLeg", Vector3.new(0.8, 1.2, 2), CFrame.new(fc + Vector3.new(dx, 0.6, dz)), WOOD, Enum.Material.Wood)
		end
	end

	-- зоны старта матча: круг на полу, светящийся обод, щит с названием и счётчиком ждущих
	local zones = Instance.new("Folder")
	zones.Name = "Zones"
	zones.Parent = model
	for _, z in ipairs(LobbyCastle.ZONES) do
		local at = c + z.offset
		local r = z.radius
		local disc = deco(part(zones, "LobbyZone", Vector3.new(0.3, 2 * r, 2 * r),
			CFrame.new(at + Vector3.new(0, 0.12, 0)) * CFrame.Angles(0, 0, math.rad(90)), z.color:Lerp(FLOOR, 0.55),
			Enum.Material.SmoothPlastic, { Shape = Enum.PartType.Cylinder, Transparency = 0.15 }))
		disc:SetAttribute("Mode", z.mode)
		disc:SetAttribute("Radius", r)
		-- обод из светящихся камней по кругу
		local n = math.floor(r * 2.2)
		for i = 0, n - 1 do
			local a = i / n * 2 * math.pi
			local p = at + Vector3.new(math.cos(a) * r, 0.25, math.sin(a) * r)
			deco(part(zones, "ZoneRim", Vector3.new(1.4, 0.5, 1.4), CFrame.new(p) * CFrame.Angles(0, -a, 0), z.color, Enum.Material.Neon))
		end
		-- щит-вывеска на столбе за кругом (со стороны стены), лицом к центру двора
		local back = Vector3.new(z.offset.X > 0 and 1 or -1, 0, 0)
		local postAt = at + back * (r + 2)
		part(zones, "ZoneSignPost", Vector3.new(0.8, 9, 0.8), CFrame.new(postAt + Vector3.new(0, 4.5, 0)), WOOD, Enum.Material.Wood)
		local board = part(zones, "ZoneSign", Vector3.new(0.6, 4, 9), CFrame.new(postAt + Vector3.new(-back.X * 0.5, 8, 0)),
			z.color:Lerp(Color3.new(0, 0, 0), 0.25), Enum.Material.WoodPlanks)
		board.CanCollide = false
		local gui = Instance.new("SurfaceGui")
		gui.Name = "ZoneLabel"
		gui.Face = back.X > 0 and Enum.NormalId.Left or Enum.NormalId.Right
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 40
		gui.LightInfluence = 0
		gui.Parent = board
		local title = Instance.new("TextLabel")
		title.Name = "Title"
		title.BackgroundTransparency = 1
		title.Size = UDim2.fromScale(1, 0.6)
		title.Font = Enum.Font.GothamBlack
		title.TextScaled = true
		title.TextColor3 = Color3.fromRGB(255, 244, 214)
		title.TextStrokeTransparency = 0.3
		title.Text = z.mode
		title.Parent = gui
		local sub = Instance.new("TextLabel")
		sub.Name = "Waiting"
		sub.BackgroundTransparency = 1
		sub.Position = UDim2.fromScale(0, 0.6)
		sub.Size = UDim2.fromScale(1, 0.38)
		sub.Font = Enum.Font.GothamBold
		sub.TextScaled = true
		sub.TextColor3 = Color3.fromRGB(235, 235, 235)
		sub.TextStrokeTransparency = 0.4
		sub.Text = "встаньте в круг"
		sub.Parent = gui
		board:SetAttribute("Mode", z.mode)
	end

	-- преграда по краю скалы на всякий случай и «потолок» на высоте стен не нужен: преграды над стенами до неба
	model.Parent = parent
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d:SetAttribute("LobbyCastle", true)
		end
	end
	if model:IsA("Model") then
		pcall(function()
			model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- двор приходит целиком, без дыр в стенах
		end)
	end
	return model
end

-- Точка появления лобби: в центре двора, к западу от фонтана
function LobbyCastle.spawnPosition()
	local c = LobbyCastle.CENTER
	return Vector3.new(c.X - 8, c.Y + 0.5, c.Z)
end

-- Точка внутри замка-лобби (с запасом на стены и прыжок)
function LobbyCastle.contains(p)
	local c, r = LobbyCastle.CENTER, LobbyCastle.HALF + 10
	return math.abs(p.X - c.X) <= r and math.abs(p.Z - c.Z) <= r and p.Y >= c.Y - 10 and p.Y <= c.Y + 80
end

return LobbyCastle
