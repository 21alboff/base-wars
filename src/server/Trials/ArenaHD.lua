-- ModuleScript "ArenaHD" -> ServerScriptService.Server.Trials
-- Одевает подземелье и арену в подробные модели (tools/arena). Постройки из деталей (Hypogeum, Arena) остаются под ними:
-- невидимые стены держат столкновения, а если модели не загрузились, видны сами детали.
--   ArenaHD.ready()             — все модели уже скачаны
--   ArenaHD.hall(hub)           — главная комната, галерея и комнаты уровней
--   ArenaHD.arena(model, at)    — арена с городом вокруг
--   ArenaHD.rack(spot, level)   — оружие на стойке бойца; ArenaHD.tint(spot, color) — цвет расы на манекене
--   ArenaHD.share()             — для клиента: зрители ReplicatedStorage.ArenaModels и образцы всех сеток ArenaSkins
-- Габариты сеток — Shared.ArenaShapes. Места записаны так же, как в сценах tools/arena/scene_*.py:
-- x вправо, y вперёд, z вверх; в Roblox это X, −Z, Y.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Map = require(Shared:WaitForChild("ArenaMap"))
local Shapes = require(Shared:WaitForChild("ArenaShapes"))
local ArenaWeapons = require(Shared:WaitForChild("ArenaWeapons"))
local Build = require(script.Parent.Build)

local ArenaHD = {}

local rgb, v3 = Color3.fromRGB, Vector3.new
local FIRE, CORE = rgb(226, 98, 18), rgb(255, 176, 70)
local ONE = Vector3.one

------------------------------------------------------------------
-- Сетки
------------------------------------------------------------------
local function HDModels()
	local ok, mod = pcall(function()
		return require(script.Parent.Parent:WaitForChild("Visuals"):WaitForChild("HDModels"))
	end)
	return ok and mod or nil
end

-- Пока картинка не приехала, сетка видна цветом самой детали: берём средний цвет картинки, а не белый
local TONE = {
	ArenaStoneSkin = rgb(134, 104, 80), ArenaMarbleSkin = rgb(152, 128, 101), ArenaFlagsSkin = rgb(133, 110, 88),
	ArenaGoodsSkin = rgb(104, 67, 46), ArenaSkin = rgb(139, 90, 69), HypogeumSkin = rgb(151, 82, 56),
	ArenaRingSkin = rgb(121, 76, 60), ArenaPropsSkin = rgb(130, 107, 85), ArenaStatueSkin = rgb(140, 96, 54),
	ArenaDummySkin = rgb(170, 134, 92), ArenaPeopleSkin = rgb(170, 120, 90), ArenaSmithSkin = rgb(150, 104, 76),
}
local TINT = { ArenaMarbleSkin = rgb(218, 212, 202) } -- светлый камень на солнце иначе белеет на слабой графике

local proto = {} -- [имя] = { деталь-образец с картинкой, поворот }

local function prototype(name)
	if proto[name] then
		return proto[name]
	end
	local shape = Shapes[name]
	local folder = ServerStorage:FindFirstChild("HDModels")
	local template = folder and folder:FindFirstChild(name)
	local mesh = template and (template:IsA("BasePart") and template or template:FindFirstChildWhichIsA("BasePart", true))
	if not shape or not mesh then
		return nil
	end
	local p = mesh:Clone()
	p:ClearAllChildren()
	p.Name = name
	p:SetAttribute("Mesh", name) -- по нему сетку узнают и после переименования
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Material = Enum.Material.SmoothPlastic
	p.Color = rgb(255, 255, 255)
	local skin = shape.skin and ServerStorage:FindFirstChild(shape.skin)
	if skin then
		local look = skin:Clone()
		look.Color = TINT[shape.skin] or look.Color
		look.Parent = p
		p.Color = TONE[shape.skin] or p.Color
	end
	-- сетка смотрит в −Z рамки: поправка та же, что у остальных моделей (атрибут Yaw)
	local turn = CFrame.Angles(0, math.rad(tonumber(template:GetAttribute("Yaw")) or 0), 0) * mesh.CFrame.Rotation
	proto[name] = { part = p, turn = turn, size = v3(table.unpack(shape.size)), center = v3(table.unpack(shape.center)) }
	return proto[name]
end

local function full(name)
	return string.sub(name, 1, 6) == "Arena_" and name or "Arena_" .. name
end

-- Ставит сетку: нуль модели в рамку cf, лицом в её −Z. scale — во сколько раз тянуть { вправо, вверх, вперёд }
-- Камень с повторяющейся кладкой лежит отдельной сеткой <имя>_T, плиты пола — <имя>_F: ставим их вместе с основной
local function put(parent, name, cf, scale, color)
	local main = nil
	for _, tail in ipairs({ "", "_T", "_F" }) do
		local p = ArenaHD.one(parent, full(name) .. tail, cf, scale, color)
		main = main or p
	end
	return main
end

function ArenaHD.one(parent, name, cf, scale, color)
	local e = prototype(name)
	if not e then
		return nil
	end
	scale = scale or ONE
	local p = e.part:Clone()
	p.Size = e.size * scale
	p.CFrame = cf * CFrame.new(e.center * scale) * e.turn
	if color then
		local look = p:FindFirstChildOfClass("SurfaceAppearance")
		if look then
			look.Color = color
		else
			p.Color = color
		end
	end
	p.Parent = parent
	return p
end
ArenaHD.put = put

function ArenaHD.ready()
	local hd = HDModels()
	local folder = hd and ServerStorage:FindFirstChild("HDModels")
	if not folder then
		return false
	end
	local ok, config = pcall(function()
		return require(Shared:WaitForChild("Config"))
	end)
	if ok and config.Graphics and config.Graphics.HDModels == false then
		return false
	end
	for name in pairs(Shapes) do
		if not folder:FindFirstChild(name) then
			return false
		end
	end
	return true
end

-- Модели ещё едут: зовёт fn, когда приехали все (ждёт до десяти минут: HDModels повторяет неудачные загрузки)
function ArenaHD.whenReady(fn)
	if ArenaHD.ready() then
		fn()
		return
	end
	task.spawn(function()
		for _ = 1, 300 do
			task.wait(2)
			if ArenaHD.ready() then
				fn()
				return
			end
		end
	end)
end

-- Точка и поворот в осях сцены
local function P(x, y, z, turn)
	local cf = CFrame.new(x, z or 0, -y)
	return turn and cf * CFrame.Angles(0, math.rad(turn), 0) or cf
end
local function S(x, y, z)
	return v3(x, z or x, y or x)
end

-- Детали постройки под моделями: твёрдые становятся невидимыми, украшения убираются. keep — имена, которые остаются как есть
local function strip(model, keep)
	for _, d in ipairs(model:GetChildren()) do
		if d:IsA("BasePart") and not keep[d.Name] then
			if d.CanCollide or d:GetAttribute("Hall") or d:FindFirstChildOfClass("SurfaceGui") or d:FindFirstChildOfClass("ProximityPrompt") then
				-- клиент показывает эту простую деталь, пока не скачал сетки (ArenaHub): иначе сквозь стены видно небо
				if d.Transparency < 1 and d.CanCollide then
					d:SetAttribute("Plain", d.Transparency)
					CollectionService:AddTag(d, "ArenaPlain")
				end
				d.Transparency = 1 -- надпись и кнопка видны и на невидимой детали
			else
				d:Destroy()
			end
		end
	end
end

local FIRE_LIGHT = 0.4 -- огней в зале полсотни, их свет складывается
local function flame(parent, cf, scale, light)
	local p = put(parent, "Flame", cf, scale, FIRE)
	if p then
		p.Name = "Torch"
		p.Material = Enum.Material.Neon
		p.Transparency = 0.25
		local core = put(parent, "Flame", cf * P(0, 0, -0.05), scale and scale * 0.6 or ONE * 0.6, CORE) -- светлая середина: иначе пламя сплошным пятном
		if core then
			core.Material = Enum.Material.Neon
		end
		if light then
			Build.light(p, rgb(255, 196, 140), light[1], light[2] * FIRE_LIGHT, light[3])
		end
	end
	return p
end

-- Факел на стене: скоба смотрит вперёд рамки
local function torch(parent, cf, light)
	put(parent, "Torch", cf)
	flame(parent, cf * P(0, 1.3, 0.95), S(1.05, 1.05, 1.1), light)
end

local function plaque(parent, sign) -- бронзовая доска под надписью
	local front = sign.CFrame
	local gui = sign:FindFirstChildOfClass("SurfaceGui")
	local w = sign.Size.X
	if gui and gui.Face == Enum.NormalId.Right then
		front, w = front * CFrame.Angles(0, -math.pi / 2, 0), sign.Size.Z
	elseif gui and gui.Face == Enum.NormalId.Left then
		front, w = front * CFrame.Angles(0, math.pi / 2, 0), sign.Size.Z
	end
	put(parent, "Plaque", front * CFrame.new(0, 0, 0.06), v3((w + 0.8) / 8.8, (sign.Size.Y + 0.5) / 2, 1))
end

------------------------------------------------------------------
-- Подземелье
------------------------------------------------------------------
local WARM = rgb(255, 214, 160)
local FLOOR_AT = 0.04 -- плиты пола: все сетки пола на одной высоте и нигде не лежат друг на друге

-- Окно под сводом: полотно света, решётка и луч в комнату
local function window(parent, wall, ray)
	local pane = put(parent, "Pane", wall, nil, rgb(255, 226, 170))
	if not pane then
		return
	end
	pane.Material = Enum.Material.Neon
	put(parent, "PaneBars", wall, nil, rgb(26, 20, 18))
	if ray then
		local from = Build.trim(parent, "WindowRay", ONE * 0.2, wall * CFrame.new(0, 16, -1) * CFrame.Angles(math.rad(-46), 0, 0), WARM)
		from.Transparency = 1
		local s = Instance.new("SpotLight")
		s.Face, s.Angle, s.Range, s.Brightness = Enum.NormalId.Front, 46, 40, 2.6
		s.Color, s.Shadows = WARM, false
		s.Parent = from
	end
end

local function hallRoom(root, at)
	local bay = Map.BAY
	for i = -2, 2 do
		local x = i * bay
		for j, y in ipairs({ 75.5, 106.5 }) do
			put(root, "Hypo_Vault", at * P(x, y))
			put(root, "Hypo_Floor", at * P(x, y, FLOOR_AT, (i + j) % 2 * 180))
		end
		for _, y in ipairs({ 60, 91, 122 }) do
			put(root, "Hypo_RibX", at * P(x, y))
		end
		local north, south = at * P(x, 122, 0, 180), at * P(x, 60)
		put(root, i == 0 and "Hypo_WallShrine" or "Hypo_WallTwin", north)
		put(root, i == 0 and "Hypo_WallArch" or "Hypo_WallTwin", south) -- посередине арка первого уровня
		if i ~= 0 then
			put(root, "Hypo_Plinth", north)
			window(root, north, true)
			window(root, south, false)
		end
	end
	for i = 0, 5 do
		local x = (i - 2.5) * bay
		for _, y in ipairs({ 60, 91, 122 }) do
			put(root, "Hypo_Pier", at * P(x, y))
		end
		for _, y in ipairs({ 75.5, 106.5 }) do
			put(root, "Hypo_RibY", at * P(x, y, 0, 90))
		end
	end
	for _, s in ipairs({ -1, 1 }) do
		local wall = at * P(s * 58, 106.5, 0, s * 90)
		put(root, s > 0 and "Hypo_WallShrine" or "Hypo_WallTwin", wall) -- слева портал в лобби, справа лавка огра
		if s < 0 then
			window(root, wall, false)
		end
		for _, k in ipairs({ -1, 1 }) do
			put(root, "Hypo_Fill", at * P(s * 58, 106.5 + k * 13.55, 0, s * 90))
		end
		-- проход в галерею и клин за ним
		local side = s > 0 and "R" or "L"
		put(root, "Ring_Mouth" .. side, at * P(s * 58, 75.5, 0, s * 90))
		put(root, "Ring_Wedge" .. side, at * P(0, 0, 0.03))
		put(root, "Ring_Rib", at * P(0, 0, 0, -s * 45 + 11.25))
		torch(root, at * P(s * 66.2, 77.6, 6.6, s * 135), { 24, 1.8 })
	end
	-- статуя в нише напротив первой арки
	put(root, "Hypo_Step", at * P(0, 122, 0, 180))
	put(root, "Hypo_Pedestal", at * P(0, 122.4, 1.6, 180))
	put(root, "Statue", at * P(0, 122.2, 4.65, 190), ONE * 0.98)
	local glow = Build.trim(root, "StatueGlow", ONE * 0.2, at * P(0, 115, 14), WARM)
	glow.Transparency = 1
	Build.light(glow, WARM, 18, 1.6, true)
	for _, s in ipairs({ -1, 1 }) do
		put(root, "Brazier", at * P(s * 9, 116.5))
		flame(root, at * P(s * 9, 116.5, 5), S(2.7, 2.7, 1.8), { 26, 2, true })
	end
	for i, x in ipairs({ -34.8, -11.6, 11.6, 34.8 }) do
		torch(root, at * P(x, 93, 6.2), { 26, 1.8, i % 2 == 0 })
		torch(root, at * P(x, 89, 6.2, 180), { 26, 1.8 })
		torch(root, at * P(x, 120, 6.2, 180))
	end
	-- угловые ниши: слева от статуи стойка, справа скамья под щитом
	ArenaHD.weapons(root, at * P(-52.1, 122, 0, 180), 10)
	put(root, "Bench", at * P(52.1, 119, 0, 180))
	put(root, "Trophy", at * P(52.1, 120.6, 6.4, 180))
	for i, a in ipairs({ { -7.9, 119.2, 1 }, { 8.2, 119, 1.1 }, { 31, 119, 1.1 }, { -31.4, 118.8, 1 }, { -9.3, 88.4, 1 }, { -14.2, 88, 1.15 }, { 14, 88.2, 1 },
		{ 55.4, 95, 1.15 }, { 53.8, 93.4, 0.95 }, { -8, 62.8, 1.1 }, { 8.2, 62.6, 1 }, { 55, 62.6, 1.1 }, { -54.6, 62.8, 1 } }) do
		put(root, "Amphora", at * P(a[1], a[2], 0, i * 50), ONE * a[3])
	end
end

-- Комната уровня: стены, решётка, пол с вырезом под платформу, цепи. cf — рамка Map.cell
-- k — во сколько раз сузить под шаг галереи
local function cell(root, cf, k)
	local narrow = v3(k, 1, 1)
	put(root, "Cell_Room", cf, narrow)
	put(root, "Cell_Bars", cf, narrow)
	put(root, "Cell_Floor", cf * P(0, 0, FLOOR_AT), narrow)
	put(root, "Cell_Pad", cf * P(0, Map.PAD_AT, -0.42), narrow) -- вровень с полом, над ним только заклёпки и кольца
	for _, x in ipairs({ -5.5, 5.5 }) do
		for _, y in ipairs({ 70, 81 }) do
			put(root, "ChainLong", cf * P(x * k, y, 17.4))
		end
	end
end

-- Один пролёт галереи: в глухих заперты ворота
local function segment(root, at, i)
	local cf = at * CFrame.Angles(0, -math.rad(Map.slotAngle(i)), 0)
	local joint = cf * CFrame.Angles(0, -math.rad(Map.CELL_STEP / 2), 0)
	local narrow = v3(Map.SQUEEZE, 1, 1)
	put(root, "Ring_Out", cf, narrow)
	put(root, "Ring_Vault", cf, narrow)
	put(root, "Ring_Floor", cf * P(0, 0, FLOOR_AT), narrow)
	put(root, "Ring_Front", cf, narrow)
	if i < Map.SLOTS then
		put(root, "Ring_Rib", cf * CFrame.Angles(0, math.rad((Map.MESH_STEP - Map.CELL_STEP) / 2), 0)) -- в модели ребро стоит на стыке через MESH_STEP / 2
		torch(root, joint * P(0, 98.9, 6.6, 180), i % 2 == 0 and { 24, 1.7 })
	end
	torch(root, cf * P(-11.4, 84.05, 6.4), { 24, 1.8, i % 3 == 1 })
	for k, x in ipairs({ 9.7, -9.5 }) do
		put(root, "Amphora", cf * P(x, 98.5, 0, i * 70 + k * 90), ONE * (0.9 + (i * 3 + k) % 4 * 0.06))
	end
	if not Map.isOpenSlot(i) then
		for _, s in ipairs({ -1, 1 }) do -- запертые ворота в глухой арке
			put(root, "Arena_Leaf", cf * P(s * 6.2, 82.6, 0, s > 0 and 180 or 0), v3(6.2 / 8.35, 12.4 / 19, 1))
		end
	end
end

-- Оружие арены (Shared.ArenaWeapons). Его сетки приезжают отдельно от остальных: пока их нет, стоит простое из деталей,
-- потом оно заменяется на том же месте
local waiting = {}
local function arm(parent, level, cf, scale, color)
	local ready = ArenaWeapons.ready(level)
	local host = parent
	if not ready then
		host = Instance.new("Folder")
		host.Name = "ArmSpare"
		host.Parent = parent
		table.insert(waiting, { host = host, parent = parent, level = level, cf = cf, scale = scale, color = color })
	end
	ArenaWeapons.place(host, level, cf, scale, color):SetAttribute("Mesh", "Arena_Weapon_" .. level) -- по нему клиент прячет дальнюю мелочь
end
function ArenaHD.rearm() -- зовёт Trials раз в полсекунды
	for i = #waiting, 1, -1 do
		local w = waiting[i]
		if not w.host.Parent then
			table.remove(waiting, i) -- стойку уже одели заново
		elseif ArenaWeapons.ready(w.level) then
			table.remove(waiting, i)
			w.host:Destroy()
			arm(w.parent, w.level, w.cf, w.scale, w.color)
		end
	end
end

-- Стойка с оружием у стены: своё блестит, до остального ещё расти
function ArenaHD.weapons(parent, wall, level)
	local m = wall * P(0, -1.6)
	put(parent, "Rack", m)
	for i = 1, 10 do
		local col, low = (i - 1) % 5, i > 5
		arm(parent, i, m * P(3.12 - 1.56 * col, 1, low and 0.75 or 4.45) * CFrame.Angles(math.rad(4), 0, 0), 0.64, -- соседние не задевают друг друга, высота по полке
			i > level and rgb(74, 66, 66) or nil)
	end
end

function ArenaHD.rack(spot, level)
	ArenaHD.weapons(spot.rack, spot.cf, level)
end

function ArenaHD.tint(spot, color)
	local look = spot.tint and spot.tint:FindFirstChildOfClass("SurfaceAppearance")
	if look then
		look.Color = color
	end
end

local function dressSpot(spot, index)
	strip(spot.model, {})
	local dummy = spot.dummy
	for _, d in ipairs(dummy:GetChildren()) do
		if d:IsA("BasePart") then
			if d.CanCollide then
				d.Transparency = 1
			else
				d:Destroy()
			end
		end
	end
	local cf = spot.cf
	local plate = spot.model:FindFirstChild("Plate")
	if plate then
		plaque(spot.model, plate)
	end
	for _, s in ipairs({ -1, 1 }) do
		put(spot.model, "Chain", cf * P(s * 2.9, 3.4, 17.35), S(1, 1, 0.95))
	end
	put(spot.model, "Hypo_Sand", cf * P(0, 9, 0.1, index % 2 * 180)) -- весь холмик заметно выше плит: иначе край с ними рябит
	for k = 1, 3 do
		put(spot.model, "Straw", cf * P(math.sin(index * 5 + k * 2.1) * 2.6, 9 + math.cos(index * 3 + k * 2.1) * 3, 0.2, index * 40 + k * 117), ONE * (0.8 + k * 0.1))
	end
	put(dummy, "Dummy", spot.ground)
	spot.tint = put(dummy, "DummyTint", spot.ground)
	put(dummy, "DummyBoss", spot.ground)
	spot.hd = true
end

-- Лавка огра и сам оружейник
local function stall(root, hub)
	local q = hub.at * Map.SELLER
	local model = root:FindFirstChild("OgreStall")
	local troll = root:FindFirstChild("OgreSeller")
	if model then
		strip(model, {})
	end
	if troll then
		troll:Destroy()
	end
	put(root, "Stall", q)
	arm(root, 6, q * P(1.6, 4.4, 4.05, 18) * CFrame.Angles(0, 0, -math.pi / 2), 0.85)
	arm(root, 4, q * P(-6, 3.6, 4.05, 6) * CFrame.Angles(0, 0, -math.pi / 2), 0.85)
	arm(root, 10, q * P(-3.6, 4.7, 4.05, -10) * CFrame.Angles(0, 0, -math.pi / 2), 0.8)
	for _, k in ipairs({ -5.7, 5.7 }) do
		ArenaHD.weapons(root, hub.at * P(-58, 106.5 + k, 0, -90), 10)
	end
	local barrel = q * P(9.6, 5.5)
	put(root, "Barrel", barrel)
	for _, w in ipairs({ { 3, 12, 0 }, { 7, -10, 60 }, { 2, 9, 140 }, { 5, -7, 200 }, { 4, 13, 290 } }) do
		arm(root, w[1], barrel * CFrame.Angles(0, math.rad(w[3]), 0) * P(0.5, 0, 5) * CFrame.Angles(0, 0, -math.rad(w[2]))
			* CFrame.Angles(math.pi, 0, 0) * P(0, 0, -0.2), 0.85)
	end
	put(root, "Grindstone", q * P(-11.2, 0.5, 0, 70))
	put(root, "Anvil", q * P(-10.8, 9, 0, 200))
	local lamp = Build.trim(root, "StallGlow", ONE * 0.2, q * P(-2, 6.5, 10), WARM)
	lamp.Transparency = 1
	Build.light(lamp, rgb(255, 196, 120), 22, 1.8, true)
	-- огр со своими костями: их двигает клиент (ArenaHub)
	local hd = HDModels()
	local smith = hd and hd.fitExact("Arena_Ogre_Smith", q * P(0, 0.2), Shapes.Arena_Ogre_Smith, 1.12)
	if smith then
		smith.Name = "OgreSmith"
		smith:SetAttribute("Frame", q)
		local skin = ServerStorage:FindFirstChild(Shapes.Arena_Ogre_Smith.skin)
		for _, d in ipairs(smith:GetDescendants()) do
			if d:IsA("MeshPart") and skin and not d:FindFirstChildOfClass("SurfaceAppearance") then
				d.CastShadow = false
				skin:Clone().Parent = d
			end
		end
		smith.Parent = root
	end
end

function ArenaHD.hall(hub)
	local root, at = hub.model, hub.at
	strip(root, { Ceiling = true, ExitVeil = true })
	-- простая плита пола уходит вместе со стенами, под швами остаётся тёмное дно, а вокруг тёмный короб: сквозь щели в
	-- кладке не светится небо
	local floor = root:FindFirstChild("Floor")
	if floor then
		local size, dark = floor.Size, rgb(38, 28, 22)
		Build.trim(root, "Shell", v3(size.X, 1, size.Z), floor.CFrame * CFrame.new(0, -0.1, 0), dark, Enum.Material.Slate)
		for _, w in ipairs({ { size.X / 2, 0, 1, size.Z }, { -size.X / 2, 0, 1, size.Z }, { 0, size.Z / 2, size.X, 1 }, { 0, -size.Z / 2, size.X, 1 } }) do
			Build.trim(root, "Shell", v3(w[3], Map.CEILING + 2, w[4]), floor.CFrame * CFrame.new(w[1], Map.CEILING / 2, w[2]), dark, Enum.Material.Slate)
		end
	end
	for _, d in ipairs(root:GetChildren()) do
		if d.Name == "Cell" then
			strip(d, { PadGlow = true, Hatch = true })
			local glow = d:FindFirstChild("PadGlow")
			if glow then
				glow.CFrame *= CFrame.new(0, -0.03 - Map.PAD_SUNK, 0) -- светится из щели вокруг платформы, ниже плит
			end
			local board = d:FindFirstChild("Board")
			if board then
				plaque(d, board)
			end
		elseif d.Name == "WayBoard" or d.Name == "ExitBoard" or d.Name == "Motto" then
			plaque(root, d)
		end
	end
	hallRoom(root, at)
	for i = 0, Map.SLOTS do
		segment(root, at, i)
	end
	for hall = 1, Map.CELLS do
		cell(root, at * Map.cell(hall), hall == 1 and 1 or Map.SQUEEZE)
	end
	for _, s in ipairs({ -1, 1 }) do -- первая арка освещена ярче всех: к ней идёт новичок
		torch(root, at * Map.cell(1) * P(s * 8.75, 84.85, 6.8), { 26, 2.6, s > 0 })
	end
	for i, spot in ipairs(hub.spots) do
		dressSpot(spot, i)
	end
	stall(root, hub)
end

------------------------------------------------------------------
-- Арена
------------------------------------------------------------------
local TAN = math.tan(math.pi / Map.SIDES)

-- Город за трибунами: стена с башнями, крыши, замок и собор. Модели те же, что в лобби.
local function city(root, at)
	local hd = HDModels()
	local ok, lobby = pcall(function()
		return require(script.Parent.Parent.Visuals:WaitForChild("LobbyHD"))
	end)
	if not hd or not ok then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "CityFar" -- на слабом устройстве клиент прячет её (ArenaHub)
	folder.Parent = root
	-- a — угол от ворот, r — расстояние, y — высота подошвы; box — ширина, высота, глубина
	local function far(name, a, r, y, box, turn, parent)
		local m = lobby.place(name, at * CFrame.Angles(0, math.rad(a), 0) * P(0, r, y, 180 + (turn or 0)), box, parent or folder)
		for _, d in ipairs(m and m:GetDescendants() or {}) do
			if d:IsA("BasePart") then
				d.CastShadow = false
			end
		end
	end
	local RW, N = Map.CITY, 12
	local span = 2 * RW * math.tan(math.pi / N)
	for i = 0, N - 1 do
		far("Lobby_CastleWall", 30 * i + 15, RW, 0, { span, 200, span }, 0, root)
		if i > 0 then
			far("Lobby_WallTower", 30 * i, RW / math.cos(math.pi / N), 0, { 200, 92.8, 200 }, 0, root)
		end
	end
	local rng = Random.new(21)
	local small, big = { "Lobby_House", "Lobby_House_2", "Lobby_House_3", "Lobby_House_4" }, { "Lobby_HouseBig", "Lobby_HouseBig_2", "Lobby_HouseBig_3" }
	local keep, dome = 15.5, -12.2 -- углы замка и собора: перед ними дома ниже или их нет
	for ring, row in ipairs({ { 165, 49, 24 }, { 215, 64, 28 } }) do
		for i = 0, row[3] - 1 do
			local a = (360 * (i + 0.5 * (ring - 1)) / row[3] + rng:NextNumber(-2.5, 2.5) + 180) % 360 - 180
			local large, y = rng:NextNumber() < 0.45, row[2] + rng:NextNumber(-9, 6)
			local open = math.abs(a - keep) < 11 or math.abs(a - dome) < 13
			if ring == 1 and math.min(math.abs(a - keep), math.abs(a - dome)) < 9 then
				y -= 12
			end
			local list, k = large and big or small, rng:NextNumber(0.95, 1.12)
			local name, turn, r = list[rng:NextInteger(1, #list)], rng:NextNumber(-24, 24), row[1] + rng:NextNumber(-8, 8)
			if not (ring == 2 and open) then
				local h = (large and 53.4 or 47) * k
				far(name, a, r, y, { 200, h, 200 }, turn)
			end
		end
	end
	far("Lobby_Keep", keep, 380, 62, { 400, 271, 400 })
	far("Lobby_Cathedral", dome, 280, 86, { 400, 128, 400 })
	far("Lobby_BellTower", 150, 235, 40, { 200, 146, 200 })
end

function ArenaHD.arena(root, origin)
	local sand = game:GetService("MaterialService"):FindFirstChild("ArenaSand")
	for _, d in ipairs(root:GetChildren()) do
		if d:IsA("BasePart") and d.Name == "Floor" and sand then
			d.MaterialVariant = "ArenaSand"
			d.Color = rgb(255, 255, 255)
		end
	end
	strip(root, { Floor = true, Tunnel = true, Shaft = true, LiftRim = true })
	local at = origin * CFrame.Angles(0, math.pi, 0) -- в сцене ворота впереди, на карте они в +Z
	local function side(a, r, z) -- a от ворот; лицом к середине
		return at * CFrame.Angles(0, math.rad(a), 0) * P(0, r, z, 180)
	end
	for s = -11, 12 do
		local a = 15 * s
		if math.abs(s) > 1 then
			local grate, box = s % 4 == 2, s == 12
			put(root, grate and "Arena_WallGrate" or "Arena_Wall", side(a, 48))
			if not grate then
				put(root, "Trophy", side(a, 48) * P(0, 0.1, 5), ONE * 0.92)
			end
			put(root, "Arena_Pilaster", side(a + 7.5, 48.55))
			put(root, "Arena_Rail", side(a, 49, 10.9))
			for k = 0, 5 do
				local r, z = Map.tier(k + 1)
				if not (box and (k == 2 or k == 3)) then
					put(root, "Arena_Tier", side(a, r, z - 3), v3(2 * (r + 0.4) * TAN / 20 + 0.002, 1, 1))
				end
				if k < 5 and not ((box or s == 11) and k > 0 and k < 4) then
					put(root, "Arena_Stair", at * CFrame.Angles(0, math.rad(a + 7.5), 0) * P(0, r / math.cos(math.pi / Map.SIDES), z, 180))
				end
			end
			local arc = side(a, 80, 25.5)
			put(root, "Arena_Arcade", arc, v3(1.02, 1, 1))
			for _, x in ipairs({ 0, 10.55 }) do
				put(root, "Arena_ColumnS", arc * P(x, 1))
			end
			for _, x in ipairs({ 5.3, -5.3 }) do
				if s % 2 == 0 then
					put(root, "StatueFar", arc * P(x, -1, 0.5), ONE * 0.9)
				else
					put(root, "Banner", arc * P(x, 1.1, 12), S(0.85, 1, 0.8))
				end
			end
			for _, x in ipairs({ -9.2, 9.2 }) do
				put(root, "Arena_Mast", arc * P(x, -0.9, 20))
			end
			if math.abs(s) > 2 then
				put(root, "Arena_Awning", arc * P(0, -0.5, 25), S(1.02, 1.25, 1.1))
			end
		end
	end
	-- ворота, створки, глашатай с трубачами
	local g = side(0, 47)
	put(root, "Arena_Gate", g)
	for _, s in ipairs({ -1, 1 }) do
		put(root, "Statue", g * P(s * 14.6, -1.6, 40), ONE * 1.15)
		put(root, "Banner", g * P(s * 14.6, 1.75, 22.6), S(1.25, 1, 1.35))
		put(root, "Brazier", g * P(s * 10.6, 7.2), ONE * 1.25)
		flame(root, g * P(s * 10.6, 7.2, 6.3), S(3, 3, 2.3), { 30, 2.2, true })
	end
	for _, leaf in ipairs(root:GetChildren()) do
		if leaf.Name == "GateLeaf" then
			strip(leaf, {})
			local s = leaf:GetAttribute("Side")
			-- петля створки: левый край сетки, у второй створки она повёрнута
			local hinge = origin * CFrame.new(s * 8.4, 0, 48.2)
			put(leaf, "Arena_Leaf", hinge * CFrame.Angles(0, s > 0 and math.pi or 0, 0))
		end
	end
	put(root, "Arena_Drape", g * P(0, -5, 25.5), S(1.06, 1, 0.98))
	local stand = g * P(0, 1.6, 25.5)
	Build.trim(root, "HeraldStep", v3(3.6, 1.6, 2.6), stand * CFrame.new(0, 0.8, 0), rgb(196, 176, 146), Enum.Material.Limestone)
	local function person(name, mesh, cf, color)
		local old = root:FindFirstChild(name)
		local m = Instance.new("Model")
		m.Name = name
		if old then
			old:Destroy()
		end
		put(m, mesh, cf, nil, color)
		m.Parent = root
		return m
	end
	local place = stand * P(0, 0.2, 1.6)
	local herald = person("Herald", "Herald", place)
	local arm = put(herald, "HeraldArm", place)
	if arm then
		arm.Name = "ArmR"
		arm:SetAttribute("Shoulder", place * CFrame.new(v3(table.unpack(Shapes.Arena_HeraldArm.joint))))
	end
	person("Trumpeter", "Trumpeter", stand * P(-5.6, 0.4, 0.1, 14))
	person("Trumpeter", "Trumpeter", stand * P(5.6, 0.4, 0.1, -14))
	-- ложа императора
	local box = side(180, Map.IMPERIAL, Map.IMPERIAL_Y)
	put(root, "Arena_Imperial", box)
	person("Emperor", "Emperor", box * P(0, -0.9, 0.05), rgb(206, 150, 236))
	-- платформа подъёмника: клиент поднимает её копию
	local lift = put(root, "Cell_Pad", origin * CFrame.new(Map.LIFT) * CFrame.new(0, -0.6, 0), v3(14 / 12, 1, 14 / 12))
	if lift then
		lift.Name = "LiftSkin"
	end
	city(root, at)
end

------------------------------------------------------------------
-- Зрители: их сажает клиент (ArenaCrowd), поэтому образцы лежат в ReplicatedStorage
------------------------------------------------------------------
function ArenaHD.share()
	if ReplicatedStorage:FindFirstChild("ArenaModels") then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "ArenaModels"
	for i = 1, 8 do
		for _, pose in ipairs({ "", "_Up" }) do
			put(folder, "Crowd_" .. i .. pose, CFrame.new())
		end
	end
	folder.Parent = ReplicatedStorage
	-- все сетки построек с картинками: клиент загружает их заранее, ещё в лобби (ArenaHub). Зал раньше арены
	local skins = Instance.new("Folder")
	skins.Name = "ArenaSkins"
	for name, shape in pairs(Shapes) do
		if shape.skin ~= "ArenaPeopleSkin" then
			local p = ArenaHD.one(skins, name, CFrame.new())
			if p then
				p:SetAttribute("Upstairs", shape.skin == "ArenaSkin" or shape.skin == "ArenaMarbleSkin" or nil)
			end
		end
	end
	skins:SetAttribute("Count", #skins:GetChildren()) -- клиент ждёт, пока приедут все
	skins.Parent = ReplicatedStorage
end

return ArenaHD
