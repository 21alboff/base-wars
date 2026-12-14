-- ModuleScript "HDModels" -> Visuals
-- HD-модели из Studio вместо моделей, собранных кодом из деталей.
--
-- Как подключить модель:
--   1. В ServerStorage создайте папку HDModels (Rojo её не трогает, она хранится в файле места).
--   2. Положите туда модель и назовите её «Раса_Что», например Kingdom_Spear или Kingdom_Barracks.
--      Раса: Kingdom, Midnight, Temple, Pirates. Что: Spear, Archer, Cavalry, Siege, Barracks, Tower, Citadel.
--   3. Всё. Если модели с таким именем нет или Config.Graphics.HDModels = false, игра строит старую модель.
--
-- Размер и положение подбираются сами: модель вписывается в габарит постройки или в рост юнита и встаёт
-- на землю. Если модель смотрит не туда, добавьте ей атрибут Yaw (число градусов, например 180 или 90).
--
-- Юнит лучше генерировать сразу по частям (части с именами вроде «left leg», «right arm with spear»):
-- тогда ноги и руки ходят и бьют, как у старых моделей. Если модель цельная, она качается, подаётся
-- вперёд при ударе и падает целиком. Цвет команды показывает флажок за спиной (у постройки — флаг
-- у входа), поэтому саму модель удобно делать в нейтральных цветах.

local ServerStorage = game:GetService("ServerStorage")

local Kit = require(script.Parent.Kit)

local HDModels = {}

local Config = nil
local function enabled()
	if not Config then
		Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Config"))
	end
	return not (Config.Graphics and Config.Graphics.HDModels == false)
end

-- Шаблон модели «Раса_Что» или nil
function HDModels.find(race, what)
	if not enabled() then
		return nil
	end
	local folder = ServerStorage:FindFirstChild("HDModels")
	local template = folder and folder:FindFirstChild(tostring(race) .. "_" .. tostring(what))
	if template and (template:IsA("BasePart") or (template:IsA("Model") and template:FindFirstChildWhichIsA("BasePart", true))) then
		return template
	end
	return nil
end

-- Копия шаблона без скриптов, с деталями, которые не мешают бою: не сталкиваются, не ловят клики и касания
local function cloneClean(template)
	local m = template:Clone()
	if m:IsA("BasePart") then -- генератор мог отдать одну деталь без модели: оборачиваем её в модель
		local holder = Instance.new("Model")
		for _, key in ipairs({ "Yaw", "Height" }) do
			holder:SetAttribute(key, template:GetAttribute(key))
		end
		holder.WorldPivot = m.CFrame
		m.Parent = holder
		m = holder
	end
	local parts = {}
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("LuaSourceContainer") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			table.insert(parts, d)
		end
	end
	return m, parts
end

-- Габарит набора деталей в системе координат frame: min и max углы
local function bounds(parts, frame)
	local lo = Vector3.new(math.huge, math.huge, math.huge)
	local hi = -lo
	for _, p in ipairs(parts) do
		local h = p.Size / 2
		for _, sx in ipairs({ -1, 1 }) do
			for _, sy in ipairs({ -1, 1 }) do
				for _, sz in ipairs({ -1, 1 }) do
					local c = frame:PointToObjectSpace(p.CFrame:PointToWorldSpace(Vector3.new(sx * h.X, sy * h.Y, sz * h.Z)))
					lo = Vector3.new(math.min(lo.X, c.X), math.min(lo.Y, c.Y), math.min(lo.Z, c.Z))
					hi = Vector3.new(math.max(hi.X, c.X), math.max(hi.Y, c.Y), math.max(hi.Z, c.Z))
				end
			end
		end
	end
	return lo, hi
end

-- Масштабирует модель в s раз и ставит серединой подошвы в точку origin, лицом в -Z origin (с учётом Yaw)
local function scaleAndPlace(m, parts, s, origin)
	if math.abs(s - 1) > 1e-3 then
		m:ScaleTo(m:GetScale() * s)
	end
	local pivot = m:GetPivot()
	local flat = CFrame.new(pivot.Position) -- без наклонов шаблона: «верх» модели — мировой верх
	local lo, hi = bounds(parts, flat)
	local foot = flat * CFrame.new((lo.X + hi.X) / 2, lo.Y, (lo.Z + hi.Z) / 2)
	local yaw = tonumber(m:GetAttribute("Yaw")) or 0
	local target = origin * CFrame.Angles(0, math.rad(yaw), 0)
	m:PivotTo(target * foot:ToObjectSpace(pivot))
end

-- Размер шаблона по осям (в мировом «верхе»)
local function extents(parts, m)
	local lo, hi = bounds(parts, CFrame.new(m:GetPivot().Position))
	return hi - lo
end

-- Флаг на древке. k — набор Kit, (x, z) — где стоит древко, древко от y0 до h, w — ширина полотнища.
-- Полотнище уходит назад (+Z). Синие: одна широкая светлая полоса, красные: две узкие (команду видно и без цвета).
local function teamFlag(k, side, x, z, y0, h, w, rank)
	local team, light = Kit.Team[side], Kit.TeamLight[side]
	local C, Mat = Kit.C, Kit.Mat
	Kit.noShadow(k.tube(w * 0.09, h - y0, x, (y0 + h) / 2, z, C.woodDark, Mat.Wood))
	local fh = w * 0.62
	local fy = h - fh / 2 - w * 0.06
	k.box(w * 0.04, fh, w, x, fy, z + w / 2, team, Mat.Fabric)
	if side == 1 then
		Kit.noShadow(k.box(w * 0.05, fh * 0.3, w * 1.01, x, fy, z + w / 2, light, Mat.Fabric))
	else
		for _, dy in ipairs({ -0.22, 0.22 }) do
			Kit.noShadow(k.box(w * 0.05, fh * 0.11, w * 1.01, x, fy + fh * dy, z + w / 2, light, Mat.Fabric))
		end
	end
	-- ранг: столько золотых колец на древке под флагом
	for i = 1, rank or 0 do
		Kit.noShadow(k.tube(w * 0.16, w * 0.07, x, fy - fh / 2 - i * w * 0.14, z, C.gold, Mat.Metal))
	end
end

------------------------------------------------------------------
-- Постройки
------------------------------------------------------------------

-- Старые постройки стоят на своём цоколе, а у HD-модели цоколя нет: в замке двор вымощен выше точки
-- постройки, и модель уходила бы в мостовую. Ищем лучом сверху настоящую поверхность под центром
-- и поднимаем модель на неё (не больше чем на 4 стада, чтобы не встать на чужую крышу).
local function groundAt(origin, model)
	local ok, hit = pcall(function()
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { model }
		return workspace:Raycast(origin.Position + Vector3.new(0, 6, 0), Vector3.new(0, -12, 0), params)
	end)
	if ok and hit then
		local lift = math.clamp(hit.Position.Y - origin.Position.Y, 0, 4)
		return origin + Vector3.new(0, lift, 0)
	end
	return origin
end

-- Ставит HD-постройку в model. origin — точка на земле под центром, перед смотрит в -Z.
-- size — габарит постройки из Config (ширина, высота, глубина). Возвращает true, если поставила.
function HDModels.building(template, model, origin, size, side, interior)
	local m, parts = cloneClean(template)
	if #parts == 0 then
		m:Destroy()
		return false
	end
	local e = extents(parts, m)
	local yaw = tonumber(m:GetAttribute("Yaw")) or 0
	if math.abs(math.cos(math.rad(yaw))) < 0.5 then
		e = Vector3.new(e.Z, e.Y, e.X) -- повёрнута на 90°: ширина и глубина меняются местами
	end
	-- старые постройки шире своей «коробки» (крыльцо, навесы, стойки), поэтому HD берём с запасом в четверть;
	-- по высоте — не выше двух «коробок». Если внутри комната, оболочка должна её целиком закрывать:
	-- стены у сгенерированного дома заметно уже его габарита (крыша и цоколь шире), поэтому запас в полтора раза.
	local fit = interior and 1.5 or 1.25
	local tall = interior and 2.5 or 2
	local s = math.min(size[1] * fit / math.max(e.X, 0.1), size[3] * fit / math.max(e.Z, 0.1),
		size[2] * tall / math.max(e.Y, 0.1))
	origin = groundAt(origin, model)
	scaleAndPlace(m, parts, s, origin)
	m.Name = "HD"
	m.Parent = model

	local k = Kit.new(model, origin, 1, nil)
	if interior then
		HDModels.room(model, origin, size, interior)
	else
		-- невидимая «коробка», чтобы сквозь дом нельзя было пройти (сталкиваться с самим мешем дорого)
		local body = Kit.solid(k.box(size[1] * 0.9, size[2], size[3] * 0.9, 0, size[2] / 2, 0, Kit.C.white, Kit.Mat.Smooth))
		body.Transparency = 1
		body.CastShadow = false
	end
	-- флаг команды у входа, слева от двери
	teamFlag(k, side, -size[1] * fit * 0.58, -size[3] * fit * 0.58, 0, size[2] * 1.1, size[1] * 0.22, 0)
	return true
end

-- Комната внутри HD-постройки: пол, стены с дверным проёмом спереди (-Z), потолок, свет и мебель
-- из шаблона «Раса_Что_Interior». Снаружи комнату закрывает сама HD-модель; когда свой или чужой
-- игрок заходит внутрь, его клиент (Interiors.client.lua) прячет у себя внешнюю модель и потолок.
-- Шаблон интерьера: модель с мебелью, опора (WorldPivot) — центр пола, перед смотрит в -Z.
-- Комната занимает габарит постройки из Config; мебель ставится как есть, без масштаба.
local Interior = {
	Wall = 0.5, -- толщина стен
	DoorWidth = 4.4,
	DoorHeight = 7,
}
function HDModels.room(model, origin, size, template)
	local C, Mat = Kit.C, Kit.Mat
	local W, D = size[1], size[3]
	local H = math.max(8, size[2] * 0.85)
	local t = Interior.Wall
	local folder = Instance.new("Model")
	folder.Name = "Interior"
	folder.Parent = model
	local k = Kit.new(folder, origin, 1, nil)
	k.box(W, 0.3, D, 0, 0.15, 0, C.wood, Mat.Planks).Name = "Floor"
	local function wall(sx, sy, sz, x, y, z)
		local p = Kit.solid(k.box(sx, sy, sz, x, y, z, C.plaster, Mat.Plaster))
		p.Name = "Wall"
		return p
	end
	wall(W, H, t, 0, H / 2, D / 2 - t / 2) -- задняя
	wall(t, H, D, -W / 2 + t / 2, H / 2, 0)
	wall(t, H, D, W / 2 - t / 2, H / 2, 0)
	-- передняя стена: два куска по бокам двери и перемычка над ней
	local dw, dh = Interior.DoorWidth, Interior.DoorHeight
	local side = (W - dw) / 2
	wall(side, H, t, -(dw / 2 + side / 2), H / 2, -D / 2 + t / 2)
	wall(side, H, t, dw / 2 + side / 2, H / 2, -D / 2 + t / 2)
	wall(dw, H - dh, t, 0, dh + (H - dh) / 2, -D / 2 + t / 2)
	-- балки под потолком и потолок (его клиент прячет, когда игрок внутри, чтобы камера видела комнату)
	for _, x in ipairs({ -W / 4, W / 4 }) do
		Kit.noShadow(k.box(0.5, 0.6, D - 2 * t, x, H - 0.3, 0, C.woodDark, Mat.Wood)).Name = "Ceiling"
	end
	local ceiling = k.box(W, 0.4, D, 0, H + 0.2, 0, C.woodDark, Mat.Wood)
	ceiling.Name = "Ceiling"
	-- тёплый свет, чтобы внутри не было темно
	local lamp = Kit.noShadow(k.box(0.6, 0.6, 0.6, 0, H - 1, 0, C.glow, Mat.Neon))
	lamp.Name = "Lamp"
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 200, 140)
	light.Range = math.max(W, D) * 1.1
	light.Brightness = 1.6
	light.Shadows = true
	light.Parent = lamp
	-- мебель
	local m = template:Clone()
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("LuaSourceContainer") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.Anchored = true
			d.CanQuery = false
			d.CanTouch = false
		end
	end
	m:PivotTo(origin)
	m.Name = "Furniture"
	m.Parent = folder
	-- клиенту: где комната и какого она размера
	model:SetAttribute("Interior", true)
	model:SetAttribute("InteriorFrame", origin)
	model:SetAttribute("InteriorSize", Vector3.new(W, H, D))
	return folder
end

------------------------------------------------------------------
-- Юниты
------------------------------------------------------------------

-- К какому суставу относится часть по её имени
local function groupOf(name)
	local n = string.lower(name)
	local left = string.find(n, "left", 1, true) or string.find(n, "лев", 1, true)
	local right = string.find(n, "right", 1, true) or string.find(n, "прав", 1, true)
	if string.find(n, "leg", 1, true) or string.find(n, "ног", 1, true) then
		if left then
			return "LegL"
		elseif right then
			return "LegR"
		end
	end
	local arm = string.find(n, "arm", 1, true) or string.find(n, "hand", 1, true) or string.find(n, "рук", 1, true)
	if arm or string.find(n, "shield", 1, true) or string.find(n, "щит", 1, true)
		or string.find(n, "spear", 1, true) or string.find(n, "weapon", 1, true) or string.find(n, "копь", 1, true) then
		if left then
			return "ArmL"
		elseif right then
			return "ArmR"
		elseif string.find(n, "shield", 1, true) or string.find(n, "щит", 1, true) then
			return "ArmL"
		elseif not arm then
			return "ArmR" -- оружие без стороны — в правой руке
		end
	end
	return "Body"
end

-- Собирает HD-юнита. Возвращает невидимую корневую деталь и модель, как Units.build.
-- Суставы (J_Body, J_LegL, J_ArmR...) те же, что у старых моделей, поэтому анимации BattleFX работают без правок.
function HDModels.unit(e, rootCFrame, parent, ConfigTable, template)
	local cls = ConfigTable.Classes[e.class]
	local model = Instance.new("Model")
	model.Name = e.class .. e.rank
	local root = Kit.newPart(model, Vector3.new(e.size[1], e.size[2], e.size[3]), rootCFrame, Kit.C.white)
	root.Name = "Root"
	root.Transparency = 1
	model.PrimaryPart = root
	model:SetAttribute("Cls", e.class)

	local origin = rootCFrame * CFrame.new(0, -e.size[2] / 2, 0)
	local scale = e.size[2] / cls.size[2]
	local k = Kit.new(model, origin, scale, root).joint("Body", 0, 0, 0)

	-- рост: как у старых моделей (у пехоты шлем выше «коробки» юнита примерно на десятую часть)
	local m, parts = cloneClean(template)
	local height = (tonumber(m:GetAttribute("Height")) or cls.size[2] * 1.12) * scale
	local e0 = extents(parts, m)
	scaleAndPlace(m, parts, height / math.max(e0.Y, 0.1), origin)

	-- раскладываем части по суставам
	local groups = {}
	for _, p in ipairs(parts) do
		local g = groupOf(p.Name)
		groups[g] = groups[g] or {}
		table.insert(groups[g], p)
	end
	local frame = origin -- локальные координаты юнита в стадах (без деления на scale)
	local bodyLo, bodyHi = bounds(groups.Body or parts, frame)
	local pivots = { Body = k }
	for _, g in ipairs({ "LegL", "LegR", "ArmL", "ArmR" }) do
		local list = groups[g]
		if list then
			local lo, hi = bounds(list, frame)
			local x, y, z
			if g == "LegL" or g == "LegR" then
				x, y, z = (lo.X + hi.X) / 2, hi.Y, (lo.Z + hi.Z) / 2 -- бедро: верх ноги
			else
				-- плечо: край туловища на высоте 78% роста (оружие и щит тянутся выше и ниже руки)
				x = (g == "ArmR") and bodyHi.X or bodyLo.X
				y = height * 0.78
				z = (bodyLo.Z + bodyHi.Z) / 2
			end
			pivots[g] = k.joint(g, x / scale, y / scale, z / scale)
		end
	end
	for g, list in pairs(groups) do
		local pivot = (pivots[g] or k).pivot
		for _, p in ipairs(list) do
			p.Anchored = false
			p.Massless = true
			local w = Instance.new("WeldConstraint")
			w.Part0 = pivot
			w.Part1 = p
			w.Parent = p
		end
	end
	for _, p in ipairs(parts) do
		p.Parent = model
	end
	m:Destroy()

	-- флажок команды за спиной; золотые кольца на древке — ранг
	local back = (bodyHi.Z + 0.1) / scale
	teamFlag(k, e.side, 0, back, height * 0.45 / scale, height * 1.25 / scale, 0.9, e.rank)

	model.Parent = parent
	return root, model
end

HDModels._groupOf = groupOf -- для тестов

return HDModels
