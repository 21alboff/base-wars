-- ModuleScript "Build" -> ServerScriptService.Server.Trials
-- Постройка Коридора испытаний из простых деталей. Один коридор на игрока, строится, когда игрок входит,
-- и убирается, когда выходит. Без потолка и без источников света: небо даёт свет, факелы — неоновые детали.
-- Около 120 деталей на коридор, чтобы на слабом компьютере не проседали кадры.
--
-- Схема (вид сверху, коридор идёт вдоль +Z от точки origin):
--   z 0..HALL       зал силы: манекен, выход в лобби, доска с силой палки
--   z HALL + (i−1)·ROOM .. + ROOM   зал уровня i; на его входе ворота i, перед воротами табличка «Начать»
--   в конце глухая стена

local Rules = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("TrialRules"))

local Build = {}

Build.WIDTH = 36
Build.HALL = 40
Build.ROOM = 60
Build.WALL = 24
Build.GATE_W = 14
Build.GATE_H = 14

local STONE = Color3.fromRGB(118, 112, 104)
local DARK = Color3.fromRGB(74, 70, 66)
local FLOOR = Color3.fromRGB(96, 90, 84)
local IRON = Color3.fromRGB(58, 58, 62)
local GOLD = Color3.fromRGB(235, 190, 90)
local FIRE = Color3.fromRGB(255, 150, 60)

local function part(parent, name, size, cf, color, material)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.Slate
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanTouch = false
	p.CastShadow = false -- тени в закрытом коридоре почти не видны, а кадры отнимают
	p.Parent = parent
	return p
end

local function deco(p)
	p.CanCollide = false
	p.CanQuery = false
	p.CastShadow = false
	return p
end

-- Надпись на грани детали
local function sign(p, face, text, size, color)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Sign"
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	gui.LightInfluence = 0
	gui.Parent = p
	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextWrapped = true
	label.TextColor3 = color or Color3.fromRGB(255, 240, 210)
	label.TextStrokeTransparency = 0.4
	label.Text = text
	label.Parent = gui
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = size or 60
	limit.Parent = label
	return label
end

local function prompt(p, action, object, hold)
	local pp = Instance.new("ProximityPrompt")
	pp.ActionText = action
	pp.ObjectText = object or ""
	pp.HoldDuration = hold or 0
	pp.MaxActivationDistance = 10
	pp.RequiresLineOfSight = false
	pp.KeyboardKeyCode = Enum.KeyCode.E
	pp.Parent = p
	return pp
end

-- Столб с неоновым факелом
local function pillar(parent, cf, height)
	part(parent, "Pillar", Vector3.new(3, height, 3), cf * CFrame.new(0, height / 2, 0), DARK, Enum.Material.Cobblestone)
	deco(part(parent, "Torch", Vector3.new(1, 1.4, 1), cf * CFrame.new(0, height + 0.7, 0), FIRE, Enum.Material.Neon))
end

-- Арка входа: два столба, перемычка с надписью
local function arch(parent, cf, width, height, text)
	pillar(parent, cf * CFrame.new(-width / 2 - 1.5, 0, 0), height)
	pillar(parent, cf * CFrame.new(width / 2 + 1.5, 0, 0), height)
	local top = part(parent, "Lintel", Vector3.new(width + 6, 3, 3), cf * CFrame.new(0, height + 1.5, 0), STONE, Enum.Material.Cobblestone)
	if text then
		sign(top, Enum.NormalId.Front, text, 50)
		sign(top, Enum.NormalId.Back, text, 50)
	end
	return top
end

-- Манекен: столб, туловище из соломы, голова-мешок. Humanoid нужен, чтобы удар героя его «видел».
local function buildDummy(parent, cf)
	local model = Instance.new("Model")
	model.Name = "Манекен силы"
	part(model, "Base", Vector3.new(4, 0.6, 4), cf * CFrame.new(0, 0.3, 0), Color3.fromRGB(90, 64, 44), Enum.Material.Wood)
	part(model, "Post", Vector3.new(0.8, 6, 0.8), cf * CFrame.new(0, 3.3, 0), Color3.fromRGB(110, 80, 52), Enum.Material.Wood)
	local body = part(model, "HumanoidRootPart", Vector3.new(2.6, 3.2, 1.6), cf * CFrame.new(0, 4.6, 0), Color3.fromRGB(205, 178, 108), Enum.Material.Fabric)
	part(model, "Arms", Vector3.new(5.2, 0.7, 0.7), cf * CFrame.new(0, 5.4, 0), Color3.fromRGB(110, 80, 52), Enum.Material.Wood)
	local head = part(model, "Head", Vector3.new(1.6, 1.6, 1.6), cf * CFrame.new(0, 7.1, 0), Color3.fromRGB(190, 160, 110), Enum.Material.Fabric)
	deco(part(model, "Target", Vector3.new(1.4, 1.4, 0.1), cf * CFrame.new(0, 4.8, -0.85), Color3.fromRGB(200, 60, 50), Enum.Material.SmoothPlastic))
	local hum = Instance.new("Humanoid")
	hum.MaxHealth = 1000
	hum.Health = 1000
	hum.DisplayName = "Манекен силы"
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.NameDisplayDistance = 40
	hum.RequiresNeck = false
	hum.BreakJointsOnDeath = false
	hum.Parent = model
	model.PrimaryPart = body
	model:SetAttribute("TrialDummy", true)
	head.CanCollide = false
	model.Parent = parent
	return model
end

-- Табличка уровня перед воротами: номер, существо, рекомендуемая сила, время, лучший результат
local function levelText(i)
	local def = Rules.Levels[i]
	return string.format("%d. %s\nСила палки от %d · %d с", i, def.name, def.rec, def.time)
end

-- Строит коридор. origin — точка на полу у задней стены зала силы.
-- Возвращает таблицу с моделями и точками, которые нужны серверу Коридора.
function Build.corridor(origin, parent)
	local W, HALL, ROOM, WALL = Build.WIDTH, Build.HALL, Build.ROOM, Build.WALL
	local n = #Rules.Levels
	local length = HALL + ROOM * n
	local base = CFrame.new(origin)
	local function at(x, y, z)
		return base * CFrame.new(x, y, z)
	end

	local folder = Instance.new("Model")
	folder.Name = "TrialCorridor"
	folder.Parent = parent

	-- Пол, стены, торцы
	part(folder, "Floor", Vector3.new(W + 4, 2, length + 4), at(0, -1, length / 2), FLOOR, Enum.Material.Slate)
	part(folder, "WallL", Vector3.new(2, WALL, length + 4), at(-W / 2 - 1, WALL / 2, length / 2), STONE, Enum.Material.Cobblestone)
	part(folder, "WallR", Vector3.new(2, WALL, length + 4), at(W / 2 + 1, WALL / 2, length / 2), STONE, Enum.Material.Cobblestone)
	part(folder, "WallBack", Vector3.new(W + 4, WALL, 2), at(0, WALL / 2, -1), STONE, Enum.Material.Cobblestone)
	part(folder, "WallEnd", Vector3.new(W + 4, WALL, 2), at(0, WALL / 2, length + 1), STONE, Enum.Material.Cobblestone)
	-- Невидимый потолок-крышка: из коридора не выпрыгнуть даже с тычком
	local lid = part(folder, "Lid", Vector3.new(W + 4, 1, length + 4), at(0, WALL + 6, length / 2), STONE)
	lid.Transparency = 1
	lid.CanQuery = false
	lid.CastShadow = false

	-- Зал силы
	deco(part(folder, "Carpet", Vector3.new(10, 0.1, HALL - 6), at(0, 0.05, HALL / 2), Color3.fromRGB(120, 40, 40), Enum.Material.Fabric))
	local dummyCf = at(0, 0, 22) -- мишенью к входу: герой подходит от выхода
	local dummy = buildDummy(folder, dummyCf)
	pillar(folder, at(-W / 2 + 2, 0, 12), 12)
	pillar(folder, at(W / 2 - 2, 0, 12), 12)
	pillar(folder, at(-W / 2 + 2, 0, 30), 12)
	pillar(folder, at(W / 2 - 2, 0, 30), 12)

	-- Выход в лобби: арка у задней стены
	arch(folder, at(0, 0, 1.5), 10, 12, "Выход")
	local exitPad = deco(part(folder, "ExitPad", Vector3.new(10, 0.2, 4), at(0, 0.1, 3), Color3.fromRGB(120, 170, 255), Enum.Material.Neon))
	exitPad.Transparency = 0.5
	local exitPrompt = prompt(exitPad, "Выйти в лобби", "Коридор испытаний")

	-- Доска на стене зала: сила палки, обновляет сервер
	local board = part(folder, "Board", Vector3.new(0.6, 8, 14), at(-W / 2 + 0.3, 7, 22), Color3.fromRGB(70, 50, 36), Enum.Material.Wood)
	local boardText = sign(board, Enum.NormalId.Right, "", 40)

	-- Уровни
	local gates, rooms, starts, plates = {}, {}, {}, {}
	for i = 1, n do
		local z0 = HALL + ROOM * (i - 1)
		local tint = i % 2 == 0 and Color3.fromRGB(104, 96, 88) or Color3.fromRGB(92, 86, 80)
		deco(part(folder, "RoomFloor", Vector3.new(W - 2, 0.1, ROOM - 4), at(0, 0.05, z0 + ROOM / 2), tint, Enum.Material.Slate))
		-- Факелы посередине зала
		pillar(folder, at(-W / 2 + 2, 0, z0 + ROOM / 2), 10)
		pillar(folder, at(W / 2 - 2, 0, z0 + ROOM / 2), 10)

		-- Стена с воротами на входе зала: два куска стены по бокам проёма
		local side = (W - Build.GATE_W) / 2
		part(folder, "GateWall", Vector3.new(side, WALL, 2), at(-W / 2 + side / 2, WALL / 2, z0), STONE, Enum.Material.Cobblestone)
		part(folder, "GateWall", Vector3.new(side, WALL, 2), at(W / 2 - side / 2, WALL / 2, z0), STONE, Enum.Material.Cobblestone)
		part(folder, "GateTop", Vector3.new(Build.GATE_W, WALL - Build.GATE_H, 2), at(0, Build.GATE_H + (WALL - Build.GATE_H) / 2, z0), STONE, Enum.Material.Cobblestone)
		local plaque = deco(part(folder, "Plaque", Vector3.new(12, 3.4, 0.4), at(0, Build.GATE_H + 2.4, z0 - 1.2), Color3.fromRGB(60, 44, 30), Enum.Material.Wood))
		local title = sign(plaque, Enum.NormalId.Front, string.format("%d · %s", i, Rules.Levels[i].name), 48, GOLD)

		-- Решётка: одна деталь, поднимается, когда ворота открыты
		local door = part(folder, "Gate", Vector3.new(Build.GATE_W, Build.GATE_H, 0.8), at(0, Build.GATE_H / 2, z0), IRON, Enum.Material.DiamondPlate)
		door.Transparency = 0.15
		gates[i] = { door = door, closed = door.CFrame, open = door.CFrame + Vector3.new(0, Build.GATE_H - 0.5, 0), title = title }

		-- Табличка «Начать» перед воротами, в предыдущем зале
		local lectern = part(folder, "Lectern", Vector3.new(4, 4, 1.2), at(10, 2, z0 - 6) * CFrame.Angles(math.rad(-15), 0, 0), Color3.fromRGB(90, 64, 44), Enum.Material.Wood)
		local info = sign(lectern, Enum.NormalId.Front, levelText(i), 40)
		local pp = prompt(lectern, "Начать бой", "Уровень " .. i, 0.4)
		plates[i] = { lectern = lectern, info = info, prompt = pp }

		rooms[i] = { z0 = z0, center = (at(0, 0, z0 + ROOM / 2)).Position }
		starts[i] = at(0, 3.5, z0 + 6)
	end

	return {
		model = folder,
		origin = origin,
		floorY = origin.Y,
		at = at,
		dummy = dummy,
		dummyCf = dummyCf,
		dummyPivot = dummy:GetPivot(),
		exitPrompt = exitPrompt,
		boardText = boardText,
		gates = gates,
		plates = plates,
		rooms = rooms,
		starts = starts, -- CFrame появления героя в зале уровня
		hallSpawn = at(0, 3.5, 8),
		length = length,
	}
end

-- Арка входа в Коридор в лобби. cf — точка на земле, арка смотрит вдоль LookVector.
function Build.lobbyArch(cf, parent)
	local model = Instance.new("Model")
	model.Name = "TrialEntrance"
	arch(model, cf, 10, 12, "Коридор испытаний")
	local pad = deco(part(model, "EnterPad", Vector3.new(10, 0.2, 4), cf * CFrame.new(0, 0.1, 0), Color3.fromRGB(255, 190, 90), Enum.Material.Neon))
	pad.Transparency = 0.4
	local pp = prompt(pad, "Войти", "Коридор испытаний")
	model.Parent = parent
	return model, pp
end

return Build
