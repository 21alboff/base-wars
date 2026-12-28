-- LocalScript "ArenaHub" -> StarterPlayerScripts.Client
-- Подземелье Арены глазами этого игрока: доски у арок (что открыто, лучшее время, хватает ли оружия), цвет платформ,
-- живой огр за прилавком и свет: факелы внизу, закат наверху. Строит всё сервер (Server.Trials.Hypogeum).

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Map = require(Shared:WaitForChild("ArenaMap"))
local Rules = require(Shared:WaitForChild("TrialRules"))
local ArenaRules = require(Shared:WaitForChild("ArenaRules"))
local Bosses = require(Shared:WaitForChild("TrialBosses"))
local WallView = require(script.Parent:WaitForChild("ArenaWallView")) -- у стены часть города уже спрятана
local LightDirector = require(script.Parent:WaitForChild("LightDirector"))
local LiteMode = require(script.Parent:WaitForChild("LiteMode"))

local player = Players.LocalPlayer
local StateEvent = ReplicatedStorage:WaitForChild("TrialRemotes"):WaitForChild("State")

local rgb = Color3.fromRGB
local LOCKED, OK, HARD, DEADLY = rgb(150, 142, 130), rgb(170, 240, 150), rgb(255, 220, 110), rgb(255, 120, 100)
local GLOW, DARK, MINE = rgb(228, 178, 84), rgb(70, 58, 48), rgb(120, 230, 120)

local state = nil

local function hub()
	local all = workspace:FindFirstChild("TrialCorridors")
	return all and all:FindFirstChild("Hypogeum")
end

local function dressCell(cell)
	local hall = cell:GetAttribute("Hall")
	local board, glow = cell:FindFirstChild("Board"), cell:FindFirstChild("PadGlow")
	local label = board and board:FindFirstChild("Text", true)
	if not state or not hall then
		return
	end
	local soon = Rules.Levels[hall].soon
	local open = not soon and hall <= (state.reached or 1)
	if label then
		local def = Rules.Levels[hall]
		local best = state.best and state.best[hall]
		local lines = string.format("Оружие уровня %d · %d с", def.weapon, def.time)
		if soon then
			lines = "Скоро: босс ещё в пути"
		elseif not open then
			lines ..= "\nЗакрыто: победите в арке " .. Map.roman(Rules.prevHall(hall))
		elseif best then
			lines ..= string.format("\nЛучшее время %d:%02d", math.floor(best / 60), math.floor(best % 60))
		else
			lines ..= "\nСтаньте на платформу"
		end
		local over = open and ArenaRules.hurtText(state.weapon, hall)
		if over then -- босс выше уровнем: предупреждаем до боя
			lines = string.format("Нужен уровень %d, у вас %d\n%s", def.weapon, state.weapon or 1, over)
		end
		label.Text = lines
		local diff = Rules.difficulty({ weapon = state.weapon or 1, reached = state.reached or 1, power2 = state.power2 }, hall)
		label.TextColor3 = not open and LOCKED or diff == "ok" and OK or diff == "hard" and HARD or DEADLY
	end
	if glow then
		local mine = state.pad and state.pad.hall == hall and not state.pad.refused
		glow.Color = mine and MINE or open and GLOW or DARK
		glow.Material = (mine or open) and Enum.Material.Neon or Enum.Material.Metal
	end
end

local function dress()
	local h = hub()
	for _, cell in ipairs(h and h:GetChildren() or {}) do
		if cell.Name == "Cell" then
			dressCell(cell)
		end
	end
end

-- Сетки и картинки подземелья и арены просим заранее, ещё в лобби. Не успели — до их приезда игрок видит
-- простые каменные детали, которые сервер спрятал под сетками (метка ArenaPlain, см. ArenaHD.strip).
local loaded = { hall = false, arena = false }
local function plain(d)
	local base = d:GetAttribute("Plain")
	if base then
		local all = workspace:FindFirstChild("TrialCorridors")
		local h = all and all:FindFirstChild("Hypogeum")
		d.Transparency = loaded[h and d:IsDescendantOf(h) and "hall" or "arena"] and 1 or base
	end
end
CollectionService:GetInstanceAddedSignal("ArenaPlain"):Connect(function(d)
	task.defer(plain, d)
end)
for _, d in ipairs(CollectionService:GetTagged("ArenaPlain")) do
	plain(d)
end
-- Простые стены прячем, только когда сетки точно приехали: иначе на плохой сети игрок упрётся в невидимую стену.
-- Картинки не ждём: сетка без картинки всё равно видна.
local function tryLoad(list)
	local meshes, failed = {}, {}
	for _, p in ipairs(list) do
		if p:IsA("MeshPart") then
			meshes[string.match(p.MeshId, "(%d+)%D*$") or ""] = p.MeshId
		end
	end
	local ok = pcall(function()
		ContentProvider:PreloadAsync(list, function(content, status)
			failed[string.match(tostring(content), "(%d+)%D*$") or ""] = status == Enum.AssetFetchStatus.Failure or status == Enum.AssetFetchStatus.TimedOut
		end)
	end)
	for id, content in pairs(meshes) do
		if failed[id] then -- движок порой сообщает о неудаче, которой не было
			local asked, status = pcall(ContentProvider.GetAssetFetchStatus, ContentProvider, content)
			ok = ok and asked and status == Enum.AssetFetchStatus.Success
		end
	end
	return ok
end
local function preload(where, list, pause)
	if not tryLoad(list) then -- ещё раз через 3, 6, 12... секунд, потом раз в минуту
		pause = pause or 3
		task.delay(pause, preload, where, list, math.min(pause * 2, 60))
		return
	end
	loaded[where] = true
	for _, d in ipairs(CollectionService:GetTagged("ArenaPlain")) do
		plain(d)
	end
end
local function loadSkins(skins)
	while #skins:GetChildren() < (skins:GetAttribute("Count") or 0) do -- содержимое папки едет следом за ней
		task.wait(1)
	end
	local hall, arena = {}, {}
	for _, p in ipairs(skins:GetChildren()) do
		table.insert(p:GetAttribute("Upstairs") and arena or hall, p)
	end
	preload("hall", hall)
	preload("arena", arena)
end
-- Картинки и сетки, которые просим заранее: при сбое ещё три раза, через 3, 6 и 12 секунд (отчёт dot 443).
-- Движок порой сообщает о неудаче, которой не было: лишний повтор ничего не стоит, уже скачанное он не качает
local function insist(list)
	for try = 0, 3 do
		local failed = false
		local ok = pcall(function()
			ContentProvider:PreloadAsync(list, function(_, status)
				failed = failed or status == Enum.AssetFetchStatus.Failure or status == Enum.AssetFetchStatus.TimedOut
			end)
		end)
		if ok and not failed or try == 3 then
			return
		end
		task.wait(3 * 2 ^ try)
	end
end
-- Песок арены — картинки материала, в образцах сеток их нет: без этого первый показ шёл на гладком полу (Studio, a2af9ced).
-- Прочитать их у самого MaterialVariant скрипту нельзя (нет права Plugin), поэтому номера здесь; что они те же, что в
-- assets/materials/ArenaSand.model.json, проверяет tests/arenasand.py. Просим через ImageLabel, как небо в LightDirector
local SAND = { 108564312090851, 139440913129892, 93879243623150 }
task.spawn(function()
	local list = {}
	for _, id in ipairs(SAND) do
		local image = Instance.new("ImageLabel")
		image.Image = "rbxassetid://" .. id
		table.insert(list, image)
	end
	insist(list)
end)
-- Босс спит в клетке за аркой: его сетки и картинки просим вне очереди, пока игрок внизу, иначе на первом показе он силуэт
local asked = setmetatable({}, { __mode = "k" })
local function askBoss(hall)
	local h = hub()
	local folder = h and h:FindFirstChild("Sleepers")
	local def = Rules.Levels[hall or 0]
	for _, entry in ipairs(folder and def and def.pack or {}) do
		for _, m in ipairs(folder:GetChildren()) do
			local hd = m.Name == Rules.Monsters[entry[1]].name and m:FindFirstChild("HD")
			if hd and not asked[hd] then
				asked[hd] = true
				task.spawn(insist, { hd })
			end
		end
	end
end
-- Папку сервер кладёт, когда сам скачает модели: может и через несколько минут
local early = ReplicatedStorage:FindFirstChild("ArenaSkins")
if early then
	task.spawn(loadSkins, early)
else
	local added
	added = ReplicatedStorage.ChildAdded:Connect(function(d)
		if d.Name == "ArenaSkins" then
			added:Disconnect()
			loadSkins(d)
		end
	end)
end

-- Дальние комнаты подгружаются по мере подхода: пишем их, когда приехали
task.spawn(function()
	local all = workspace:WaitForChild("TrialCorridors", 120)
	if all then
		all.DescendantAdded:Connect(function(d)
			if d.Name == "Board" or d.Name == "PadGlow" or d.Name == "Sign" then
				task.defer(function()
					local cell = d:FindFirstAncestor("Cell")
					if cell then
						dressCell(cell)
					end
				end)
			end
		end)
	end
end)

-- Ночь на арене могильщика: когда темнеть, решает TrialBoss (атрибут игрока ArenaDark)
local LIGHTS = { Arena = true, ArenaNight = true, Hypogeum = true }
local function useLight()
	if state and state.inside then
		LightDirector.use(not state.arena and "Hypogeum" or player:GetAttribute("ArenaDark") and "ArenaNight" or "Arena")
	end
end
player:GetAttributeChangedSignal("ArenaDark"):Connect(useLight)

StateEvent.OnClientEvent:Connect(function(s)
	if typeof(s) ~= "table" then
		return
	end
	state = s
	-- дома свет ведёт HomeWorld: возвращаем лобби, только если сами его меняли
	if s.inside then
		useLight()
	elseif LIGHTS[LightDirector.current()] then
		LightDirector.use(nil)
	end
	if s.inside then
		dress()
		askBoss(s.pad and s.pad.hall)
		askBoss(s.reached or 1)
	end
end)

------------------------------------------------------------------
-- Огр за прилавком: дышит, переминается, поворачивает голову к покупателю
------------------------------------------------------------------
local ogre = nil -- { model, hd, bones, frame, rig }
RunService.Heartbeat:Connect(function()
	if not state or not state.inside or state.arena then
		return
	end
	local h = hub()
	local model = h and h:FindFirstChild("OgreSeller")
	local hd = model and model:FindFirstChild("HD")
	local cam = workspace.CurrentCamera
	local frame = model and model:GetAttribute("BodyFrame")
	if not hd or not frame or not cam or (cam.CFrame.Position - frame.Position).Magnitude > 90 then
		return
	end
	if not ogre or ogre.hd ~= hd then
		local bones = Bosses.bones(hd, model:GetAttribute("Look"), frame)
		if not bones then
			return -- кости ещё едут
		end
		ogre = { hd = hd, bones = bones, turn = 0, rig = { look = model:GetAttribute("Look"), scale = model:GetAttribute("Scale") or 1, height = model:GetAttribute("RootHeight") } }
	end
	local t = os.clock()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local goal = 0
	if root then
		local rel = frame:PointToObjectSpace(root.Position)
		if rel.Z < -2 and rel.Magnitude < 40 then
			goal = math.clamp(math.atan2(-rel.X, -rel.Z), -0.8, 0.8)
		end
	end
	ogre.turn += (goal - ogre.turn) * 0.08
	local moves = Bosses.pose(ogre.rig, 1)
	local breath = math.sin(t * 1.7)
	moves.Head = CFrame.Angles(math.rad(2 * breath), ogre.turn, 0) * moves.Head
	moves.ArmL = CFrame.Angles(math.rad(10 + 3 * breath), 0, math.rad(-4 - 2 * breath)) * moves.ArmL
	moves.ArmR = CFrame.Angles(math.rad(6 + 3 * breath), 0, math.rad(4 + 2 * breath)) * moves.ArmR
	Bosses.bend(ogre.bones, moves)
end)

------------------------------------------------------------------
-- Подробная модель огра (Server.Trials.ArenaHD): дышит, следит за покупателем, моргает, шевелит ушами
------------------------------------------------------------------
-- поза у прилавка: кость → поворот вокруг осей модели, градусы (вбок-вперёд X, вокруг себя Y)
local SMITH = { RightArm = { 48, 0 }, RightForeArm = { 34, 24 }, LeftArm = { 22, 0 }, LeftForeArm = { 62, -22 }, Jaw = { -4, 0 } }
local smith = nil -- { model, bones = { [имя] = { bone, rest } }, turn }

local function bendSmith(t, look)
	local breath = math.sin(t * 1.7)
	local blink = math.max(0, math.sin(t * 0.9 + math.sin(t * 0.37) * 2) * 30 - 29)
	local extra = {
		Spine = { 1.4 * breath, look * 0.25 },
		Head = { 2.2 * math.sin(t * 0.8), look * 0.75 },
		RightArm = { 3 * breath, 0 }, LeftArm = { -3 * breath, 0 },
		RightLid = { -62 * blink, 0 }, LeftLid = { -62 * blink, 0 },
		RightEar = { 0, 9 * math.max(0, math.sin(t * 2.3) - 0.6) * 2.5 }, LeftEar = { 0, -9 * math.max(0, math.sin(t * 1.9) - 0.6) * 2.5 },
	}
	for name, b in pairs(smith.bones) do
		local base, add = SMITH[name], extra[name]
		if base or add then
			local x, y = (base and base[1] or 0) + (add and add[1] or 0), (base and base[2] or 0) + (add and add[2] or 0)
			b.bone.Transform = b.rest:Inverse() * CFrame.Angles(0, math.rad(y), 0) * CFrame.Angles(math.rad(x), 0, 0) * b.rest
		end
	end
end

RunService.Heartbeat:Connect(function()
	if not state or not state.inside or state.arena then
		return
	end
	local h = hub()
	local model = h and h:FindFirstChild("OgreSmith")
	local frame, cam = model and model:GetAttribute("Frame"), workspace.CurrentCamera
	if not frame or not cam or (cam.CFrame.Position - frame.Position).Magnitude > 100 then
		return
	end
	if not smith or smith.model ~= model or not smith.bones.Head then
		smith = { model = model, bones = {}, turn = 0 }
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("Bone") then
				smith.bones[d.Name] = { bone = d, rest = frame:ToObjectSpace(d.WorldCFrame).Rotation }
			end
		end
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local goal = 0
	if root then
		local rel = frame:PointToObjectSpace(root.Position)
		if rel.Z < -2 and rel.Magnitude < 40 then
			goal = math.clamp(math.deg(math.atan2(-rel.X, -rel.Z)), -48, 48)
		end
	end
	smith.turn += (goal - smith.turn) * 0.08
	bendSmith(os.clock(), smith.turn)
end)

------------------------------------------------------------------
-- Чего в зале не видно, то не рисуем. Стены глухие, но Roblox всё равно рисует всё за ними: мелочь прячем за REACH.small
-- стадов, обстановку соседних комнат за REACH.cell, кладку дальней половины галереи за REACH.wall.
-- В лёгкой графике ещё горят только LAMPS ближних огней, а пламя сплошное: прозрачное дороже.
------------------------------------------------------------------
local REACH = { small = 60, cell = 90, thing = 125, wall = 150 }
local FULL = 1.4 -- в полной графике видно дальше
local LAMPS = 4
local SMALL = { Arena_Straw = true, Arena_ChainLong = true, Arena_Chain = true, Arena_Amphora = true, Arena_Hypo_Sand = true, Arena_Bench = true }
local PLAIN_FIRE = rgb(244, 134, 36)
local shown = { root = nil, dirty = true, at = 0, list = {}, lamps = {}, lite = nil }

local function collect(h)
	shown.list, shown.lamps, shown.dirty, shown.lite = {}, {}, false, nil
	for _, d in ipairs(h:GetDescendants()) do
		if d:IsA("PointLight") and d:GetAttribute("KeepInLite") and d.Parent:IsA("BasePart") then
			table.insert(shown.lamps, { light = d, pos = d.Parent.Position })
		elseif d:IsA("BasePart") and d.Transparency < 1 then
			local name = d:GetAttribute("Mesh")
			local reach
			if d:FindFirstAncestor("Sleepers") then
				reach = REACH.cell
			elseif name then
				local tail = string.sub(name, -2)
				reach = (SMALL[name] or string.find(name, "Weapon_", 1, true)) and REACH.small or (tail == "_T" or tail == "_F") and REACH.wall
					or d:FindFirstAncestor("Cell") and REACH.cell or REACH.thing
			end
			if reach then
				local fire = name == "Arena_Flame" and (d.Name == "Torch" and "outer" or "core") or nil
				-- кладка и пол повторяют простые стены: пока видны те, сетки прячем, иначе они рябят друг сквозь друга
				local double = name ~= nil and reach == REACH.wall
				table.insert(shown.list, { part = d, pos = d.Position, reach = reach, fire = fire, color = d.Color, clear = d.Transparency, double = double })
			end
		end
	end
end

local function thin(h)
	if shown.root ~= h then
		shown.root, shown.dirty = h, true
		h.DescendantAdded:Connect(function(d)
			if d:IsA("BasePart") or d:IsA("PointLight") then
				shown.dirty = true
			end
		end)
	end
	local now = os.clock()
	if shown.dirty and now - shown.at > 2 then
		shown.at = now
		for _, e in ipairs(shown.list) do -- вернуть пламени его вид, иначе запомним уже изменённый
			if e.fire == "outer" then
				e.part.Color, e.part.Transparency = e.color, e.clear
			end
		end
		collect(h)
	end
	local lite, eye = LiteMode.isOn(), workspace.CurrentCamera.CFrame.Position
	for _, e in ipairs(shown.list) do
		if lite ~= shown.lite and e.fire == "outer" then
			e.part.Color, e.part.Transparency = lite and PLAIN_FIRE or e.color, lite and 0 or e.clear
		end
		local hide = (e.pos - eye).Magnitude > e.reach * (lite and 1 or FULL) or lite and e.fire == "core" or e.double and not loaded.hall
		if hide ~= e.hide then
			e.hide = hide
			e.part.LocalTransparencyModifier = hide and 1 or 0
		end
	end
	if lite then
		table.sort(shown.lamps, function(a, b)
			return (a.pos - eye).Magnitude < (b.pos - eye).Magnitude
		end)
	end
	for i, l in ipairs(shown.lamps) do
		local on = not lite or i <= LAMPS
		if l.light.Enabled ~= on then
			l.light.Enabled = on
		end
	end
	shown.lite = lite
end

local thinAt, thinLoaded = 0, false
RunService.Heartbeat:Connect(function()
	local t = os.clock()
	if t - thinAt < 0.35 and thinLoaded == loaded.hall or not state or not state.inside or state.arena then
		return
	end
	thinAt, thinLoaded = t, loaded.hall
	local h = hub()
	if h and workspace.CurrentCamera then
		thin(h)
	end
end)

------------------------------------------------------------------
-- Огонь дрожит, на слабом устройстве далёкий город за ареной не рисуется
------------------------------------------------------------------
local flames, scanAt, step = {}, 0, 0
local function scan()
	table.clear(flames)
	local all, cam = workspace:FindFirstChild("TrialCorridors"), workspace.CurrentCamera
	if not all or not cam then
		return
	end
	local place = not state.arena and hub() -- на арене огнём управляет показ боя (TrialBoss)
	for _, p in ipairs(place and place:GetChildren() or {}) do
		if p:IsA("MeshPart") and p.Name == "Torch" and (p.Position - cam.CFrame.Position).Magnitude < (LiteMode.isOn() and 40 or 70) then
			if not p:GetAttribute("Foot") then
				p:SetAttribute("Foot", p.CFrame * CFrame.new(0, -p.Size.Y / 2, 0))
				p:SetAttribute("Base", p.Size)
			end
			table.insert(flames, { part = p, size = p:GetAttribute("Base"), foot = p:GetAttribute("Foot"), seed = p.Position.X * 3.1 + p.Position.Z * 1.7 })
		end
	end
	local lite = LiteMode.isOn() and 1 or 0
	for _, a in ipairs(all:GetChildren()) do
		local city = a:FindFirstChild("CityFar")
		for _, d in ipairs(city and city:GetDescendants() or {}) do
			if d:IsA("BasePart") then
				WallView.set(d, lite)
			end
		end
	end
end

RunService.Heartbeat:Connect(function()
	if not state or not state.inside then
		return
	end
	local t = os.clock()
	if t - scanAt > 2 then
		scanAt = t
		scan()
	end
	if t - step < (LiteMode.isOn() and 0.12 or 0.05) then
		return
	end
	step = t
	for _, f in ipairs(flames) do
		if f.part.Parent then
			local up = 1 + 0.13 * math.sin(t * 9 + f.seed) + 0.09 * math.sin(t * 15.3 + f.seed * 2)
			local wide = 1 - (up - 1) * 0.5
			f.part.Size = f.size * Vector3.new(wide, up, wide)
			f.part.CFrame = f.foot * CFrame.new(0, f.size.Y * up / 2, 0) * CFrame.Angles(0.06 * math.sin(t * 6 + f.seed), 0, 0.06 * math.sin(t * 7.3 + f.seed))
		end
	end
end)
