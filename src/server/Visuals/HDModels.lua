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
local Solids = require(script.Parent:WaitForChild("Solids"))
local KeepWalls = require(script.Parent:WaitForChild("KeepWalls"))
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Grounding = require(Shared:WaitForChild("Grounding"))
local GroundRigs = require(Shared:WaitForChild("GroundRigs"))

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

-- Роль части HD-оболочки по имени (генератор режет здание на части по нашим именам)
local function roleOf(name)
	local n = string.lower(name)
	local function has(...)
		for _, w in ipairs({ ... }) do
			if string.find(n, w, 1, true) then
				return true
			end
		end
		return false
	end
	if has("door", "двер", "gate") then
		return "door"
	elseif has("window", "окн", "окон") then
		return "window"
	elseif has("roof", "крыш", "chimney", "труб") then
		return "roof"
	end
	return "body"
end

-- Дверь шаблона (деталь с ролью door) после поворота на Yaw смотрит назад, в +Z?
local function doorBehind(m, parts)
	local yaw = tonumber(m:GetAttribute("Yaw")) or 0
	local frame = CFrame.new(m:GetPivot().Position) * CFrame.Angles(0, -math.rad(yaw), 0)
	local doors = {}
	for _, p in ipairs(parts) do
		if roleOf(p.Name) == "door" then
			table.insert(doors, p)
		end
	end
	if #doors == 0 then
		return false -- у моделей из облака дверь нарисована на самой оболочке, она всегда в -Z
	end
	local lo, hi = bounds(parts, frame)
	local dlo, dhi = bounds(doors, frame)
	return (dlo.Z + dhi.Z) / 2 - (lo.Z + hi.Z) / 2 > (hi.Z - lo.Z) * 0.1
end

-- Ставит HD-постройку в model. origin — точка на земле под центром, перед смотрит в -Z (к врагу).
-- size — габарит постройки из Config (ширина, высота, глубина). interior — шаблон мебели или nil.
-- Атрибуты шаблона: Yaw (поворот), Fit (во сколько раз оболочка шире габарита из Config), Tall (предел высоты
-- в «коробках»). Возвращает true, если поставила.
-- opts (необязательно): roof — высота в стадах, на которой у здания должна оказаться плоская крыша (для Цитадели:
-- на ней стоит общий штаб игрока). Тогда модель масштабируется ровно под эту высоту (атрибут шаблона RoofAt —
-- доля высоты модели, где у неё плоская крыша, по умолчанию 1), стоит точно на origin и не разворачивается.
function HDModels.building(template, model, origin, size, side, interior, opts)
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
	local fit = tonumber(m:GetAttribute("Fit")) or (interior and 1.5 or 1.25)
	local tall = tonumber(m:GetAttribute("Tall")) or (interior and 2.5 or 2) * fit / (interior and 1.5 or 1.25)
	local s = math.min(size[1] * fit / math.max(e.X, 0.1), size[3] * fit / math.max(e.Z, 0.1),
		size[2] * tall / math.max(e.Y, 0.1))
	local roof = opts and opts.roof
	if roof then
		local at = math.clamp(tonumber(m:GetAttribute("RoofAt")) or 1, 0.3, 1)
		s = roof / math.max(e.Y * at, 0.1)
	else
		origin = groundAt(origin, model)
	end
	-- казарма стоит за Цитаделью: перед origin (к врагу) — это и есть двор. Дверь смотрит туда, а не на заднюю стену,
	-- и к ней ведёт дорожка жителей (HomeBaseRules.Homes)
	if interior and not roof and doorBehind(m, parts) then
		origin = origin * CFrame.Angles(0, math.pi, 0) -- у шаблонов из файла Studio дверь после Yaw оказывается сзади
	end
	scaleAndPlace(m, parts, s, origin)
	m.Name = "HD"
	m.Parent = model
	local lo, hi = bounds(parts, origin)
	if not interior and not roof then
		-- на склоне: опускаем здание до самой низкой точки земли под подошвой, чтобы край не висел в воздухе
		-- (groundAt смотрит только в центр). Восемь лучей по кругу, не больше 3 стадов.
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { model }
		local r = math.min(hi.X - lo.X, hi.Z - lo.Z) * 0.45
		local footY = (origin * CFrame.new(0, lo.Y, 0)).Position.Y
		local sink = 0
		for i = 0, 7 do
			local a = i * math.pi / 4
			local p = origin * CFrame.new((lo.X + hi.X) / 2 + math.cos(a) * r, lo.Y + 6, (lo.Z + hi.Z) / 2 + math.sin(a) * r)
			local hit = workspace:Raycast(p.Position, Vector3.new(0, -16, 0), params)
			if hit then
				sink = math.max(sink, footY - hit.Position.Y)
			end
		end
		sink = math.min(sink, 3)
		if sink > 0.05 then
			m:PivotTo(m:GetPivot() - Vector3.new(0, sink, 0))
		end
	end

	local k = Kit.new(model, origin, 1, nil)
	if opts and opts.look then -- своя база: по этим атрибутам клиент рисует облики и ставит камеру редактора
		HDModels.lookAt(model, opts.look, origin * CFrame.new((lo.X + hi.X) / 2, lo.Y, (lo.Z + hi.Z) / 2), hi - lo)
	end
	if interior then
		local ro = origin
		if roof then
			-- корпус Цитадели стоит на её основании, а пол зала кладём на настоящую землю (мостовая двора выше)
			ro = groundAt(origin, model)
			local dy = Vector3.new(0, ro.Position.Y - origin.Position.Y, 0)
			lo, hi = lo - dy, hi - dy
		end
		HDModels.room(model, ro, interior, m, parts, lo, hi)
		if roof then
			KeepWalls.add(model, string.match(template.Name, "^(%a+)_Citadel"), origin * CFrame.new((lo.X + hi.X) / 2, 0, (lo.Z + hi.Z) / 2))
		else
			Solids.add(model, template.Name, origin * CFrame.new((lo.X + hi.X) / 2, lo.Y, (lo.Z + hi.Z) / 2), hi.Y - lo.Y)
			if opts and opts.look then
				HDModels.ownShell(model) -- казарма: под вторым фасадом её прежние скаты и стены не остаются
			end
		end
	else
		-- невидимая «коробка», чтобы сквозь дом нельзя было пройти (сталкиваться с самим мешем дорого)
		local body = Kit.solid(k.box(size[1] * 0.9, size[2], size[3] * 0.9, 0, size[2] / 2, 0, Kit.C.white, Kit.Mat.Smooth))
		body.Transparency = 1
		body.CastShadow = false
	end
	-- флаг команды у угла дома, слева от фасада
	local w = size[1] * 0.22
	teamFlag(k, side, lo.X - w * 0.3, lo.Z - w * 0.3, 0, math.max(size[2] * 1.1, (hi.Y - lo.Y) * 0.8), w, 0)
	return true
end

-- Пометить здание для обликов: LookFrame — середина подошвы, +Z наружу от фасада, LookSize — габарит
function HDModels.lookAt(model, id, frame, size)
	model:SetAttribute("Look", id)
	model:SetAttribute("LookFrame", frame * CFrame.Angles(0, math.pi, 0))
	model:SetAttribute("LookSize", size)
	pcall(function()
		game:GetService("CollectionService"):AddTag(model, "LookHouse")
	end)
end

-- Пометить твёрдую форму самого дома: другой облик (LookDraw) убирает её и ставит свою. Твёрдые предметы у дома не трогаем
function HDModels.ownShell(house)
	for _, p in ipairs(house:GetChildren()) do
		if p:IsA("BasePart") and (p.Name == "Form" or p.Name == "Body") then
			p:SetAttribute("HouseShell", true)
		end
	end
end

-- Стена с проёмами. k — набор Kit в системе комнаты, стена стоит вдоль оси u (X или Z) на расстоянии c
-- от центра, длина L, высота H, толщина t. holes — список { u0, u1, y0, y1 } в координатах вдоль стены.
-- Стена режется на прямоугольники так, чтобы проёмы остались пустыми.
local function wallWithHoles(k, alongX, c, L, H, t, holes, color, material)
	local us = { -L / 2, L / 2 }
	for _, h in ipairs(holes) do
		table.insert(us, math.clamp(h[1], -L / 2, L / 2))
		table.insert(us, math.clamp(h[2], -L / 2, L / 2))
	end
	table.sort(us)
	local made = {}
	for i = 1, #us - 1 do
		local a, b = us[i], us[i + 1]
		if b - a > 0.05 then
			local mid = (a + b) / 2
			-- какие высоты заняты проёмами на этом отрезке
			local cuts = {}
			for _, h in ipairs(holes) do
				if h[1] < mid and h[2] > mid then
					table.insert(cuts, { math.max(0, h[3]), math.min(H, h[4]) })
				end
			end
			table.sort(cuts, function(x, y)
				return x[1] < y[1]
			end)
			local y = 0
			local function piece(y0, y1)
				if y1 - y0 > 0.05 then
					local p
					if alongX then
						p = k.box(b - a, y1 - y0, t, mid, (y0 + y1) / 2, c, color, material)
					else
						p = k.box(t, y1 - y0, b - a, c, (y0 + y1) / 2, mid, color, material)
					end
					Kit.solid(p).Name = "Wall"
					table.insert(made, p)
				end
			end
			for _, cut in ipairs(cuts) do
				piece(y, cut[1])
				y = math.max(y, cut[2])
			end
			piece(y, H)
		end
	end
	return made
end

-- Комната внутри HD-постройки: пол, стены с настоящими проёмами двери и окон, потолок, свет и мебель
-- из шаблона «Раса_Что_Interior». Комната повторяет стены оболочки: если генератор отдал дверь (door)
-- и окна (window) отдельными частями, проёмы вырезаются ровно под ними, окна становятся полупрозрачными,
-- а дверь — двумя настоящими створками на петлях (их открывает клиент, Interiors.client.lua). Крыша (roof) твёрдая.
-- Когда игрок внутри, его клиент прячет у себя оболочку и потолок, дверь остаётся.
-- Шаблон интерьера: модель с мебелью, опора (WorldPivot) — центр пола, перед (дверь) смотрит в -Z.
-- Атрибуты шаблона оболочки: Room (доля габарита оболочки под комнату, 0.72), RoomHeight (доля высоты, 0.5).
-- Стили дверей комнат: цвет и материал створок, полос, колец и рамы. DoorStyle у оболочки выбирает стиль;
-- без него — по расе из имени шаблона интерьера (RACE_DOOR).
local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end
local M = Enum.Material
local DOOR_STYLES = {
	oak = { leaf = rgb(124, 88, 54), leafMat = M.WoodPlanks, strap = rgb(46, 43, 40), strapMat = M.CorrodedMetal, strapW = 0.3,
		edge = rgb(74, 50, 32), ring = rgb(168, 132, 58), frame = rgb(74, 50, 32), frameMat = M.Wood, frameW = 1.1 },
	oakStone = { leaf = rgb(110, 74, 44), leafMat = M.WoodPlanks, strap = rgb(46, 43, 40), strapMat = M.CorrodedMetal, strapW = 0.3,
		edge = rgb(74, 50, 32), ring = rgb(60, 58, 60), frame = rgb(176, 171, 158), frameMat = M.Cobblestone, frameW = 1.2 },
	chapel = { leaf = rgb(120, 72, 40), leafMat = M.WoodPlanks, strap = rgb(40, 38, 40), strapMat = M.Metal, strapW = 0.22,
		edge = rgb(84, 52, 30), ring = rgb(214, 172, 62), frame = rgb(226, 222, 210), frameMat = Kit.Mat.Limestone, frameW = 1.0,
		inside = true }, -- у часовни вокруг двери свой резной портал: рама прячется за ним, а не ложится сверху светлой плитой
	lab = { leaf = rgb(92, 66, 50), leafMat = M.WoodPlanks, strap = rgb(56, 54, 62), strapMat = M.Metal, strapW = 0.34,
		edge = rgb(60, 44, 36), ring = rgb(56, 54, 62), frame = rgb(110, 104, 120), frameMat = M.Cobblestone, frameW = 1.2 },
	lacquer = { leaf = rgb(150, 44, 36), leafMat = M.Wood, strap = rgb(190, 150, 70), strapMat = M.Metal, strapW = 0.16,
		edge = rgb(110, 30, 26), ring = rgb(214, 172, 62), frame = rgb(120, 34, 28), frameMat = M.Wood, frameW = 0.9 },
	plank = { leaf = rgb(150, 108, 64), leafMat = M.WoodPlanks, strap = rgb(58, 56, 58), strapMat = M.Metal, strapW = 0.32,
		edge = rgb(100, 70, 42), ring = rgb(58, 56, 58), frame = rgb(108, 78, 48), frameMat = M.Wood, frameW = 1.0 },
	grate = { grate = true, leaf = rgb(52, 54, 60), leafMat = M.Metal, strap = rgb(80, 70, 50), strapMat = M.Metal, strapW = 0.3,
		edge = rgb(52, 54, 60), ring = rgb(214, 172, 62), frame = rgb(140, 138, 134), frameMat = M.Cobblestone, frameW = 1.2 },
}
local RACE_DOOR = { Kingdom = "oak", Midnight = "lab", Temple = "lacquer", Pirates = "plank" }

-- Пологий въезд: верхняя грань идёт от (z0, y0) до (z1, y1). На ступеньках герой с короткими ногами (HipHeight 0,86)
-- застревает, а на тонкой плите круче 1 к 3 его подбрасывало (колокол Лотоса, Studio, f5706a8): длина не меньше трёх
-- подъёмов. stone = { цвет, материал }: видимый каменный пандус толщиной 1,2; без него въезд невидимый
function HDModels.ramp(k, w, x, z0, y0, z1, y1, stone)
	local run, rise = z1 - z0, y1 - y0
	local angle = math.atan2(rise, run)
	local t = stone and 1.2 or 0.2
	local len = math.sqrt(run * run + rise * rise)
	local function plate(pw, px, up, thick, color, material)
		local d = up - thick / 2 -- середина плиты вдоль нормали к верхней грани
		return k.box(pw, thick, len, px, (y0 + y1) / 2 + d * math.cos(angle), (z0 + z1) / 2 - d * math.sin(angle), color, material, -math.deg(angle), 0, 0)
	end
	local p = Kit.solid(plate(w, x, 0, t, stone and stone[1] or Kit.C.white, stone and stone[2] or Kit.Mat.Smooth))
	p.Name = "DoorRamp"
	if stone then
		for _, e in ipairs({ -1, 1 }) do -- бортики
			Kit.noShadow(plate(0.4, x + e * (w / 2 + 0.15), 0.25, t + 0.25, stone[1]:Lerp(Color3.new(0, 0, 0), 0.12), stone[2]))
		end
	else
		p.Transparency = 1
		p.CastShadow = false
	end
end

-- Цвет и материал стен залов главных башен на своей базе
local HALL_WALLS = {
	Midnight_Citadel = { Color3.fromRGB(172, 162, 190), Kit.Mat.Stone },
	Temple_Citadel = { Color3.fromRGB(206, 160, 104), Kit.Mat.Planks }, -- штукатурка и кремовая выходила серой и гладкой
}

local Interior = {
	Wall = 0.5, -- толщина стен
	Inset = 0.72, -- стены сгенерированного дома от его габарита (крыша и цоколь шире стен)
}
function HDModels.room(model, origin, template, shell, parts, lo, hi)
	local C, Mat = Kit.C, Kit.Mat
	local t = Interior.Wall
	local inset = tonumber(shell:GetAttribute("Room")) or Interior.Inset
	local cx, cz = (lo.X + hi.X) / 2, (lo.Z + hi.Z) / 2
	local sw, sd = (hi.X - lo.X) * inset, (hi.Z - lo.Z) * inset
	-- RoomRect = "x0,x1,z0,z1": где стены дома внутри габарита оболочки, долями от 0 до 1 (в осях постройки:
	-- X вправо, Z назад). Нужен, когда коробка стен смещена от центра габарита (труба, пристройка сбоку).
	local rect = shell:GetAttribute("RoomRect")
	if type(rect) == "string" then
		local f = {}
		for v in string.gmatch(rect, "[%d%.]+") do
			table.insert(f, tonumber(v))
		end
		if #f == 4 and f[2] > f[1] and f[4] > f[3] then
			local x0, x1 = lo.X + (hi.X - lo.X) * f[1], lo.X + (hi.X - lo.X) * f[2]
			local z0, z1 = lo.Z + (hi.Z - lo.Z) * f[3], lo.Z + (hi.Z - lo.Z) * f[4]
			cx, cz, sw, sd = (x0 + x1) / 2, (z0 + z1) / 2, x1 - x0, z1 - z0
		end
	end
	local H = math.clamp((hi.Y - lo.Y) * (tonumber(shell:GetAttribute("RoomHeight")) or 0.5), 8, 14)

	-- части оболочки по ролям
	local doors, windows = {}, {}
	for _, p in ipairs(parts) do
		local r = roleOf(p.Name)
		if r == "door" then
			table.insert(doors, p)
		elseif r == "window" and math.max(p.Size.X, p.Size.Z) >= 3 and p.Size.Y >= 2 then
			-- мелочь, которую генератор назвал окном (бывает ящик у входа), окном не считаем
			table.insert(windows, p)
			p.Transparency = math.max(p.Transparency, 0.45)
			p.CastShadow = false
		elseif r == "roof" then
			p.CanCollide = true -- по крыше не пройти насквозь
		end
	end

	-- в какую сторону смотрит дверь: по умолчанию вперёд (-Z), иначе туда, где стоит дверь оболочки
	local center = origin * CFrame.new(cx, 0, cz)
	local turn = 0
	if #doors > 0 then
		local dlo, dhi = bounds(doors, center)
		local d = (dlo + dhi) / 2
		if math.abs(d.X) / sw > math.abs(d.Z) / sd then
			turn = d.X > 0 and math.pi / 2 or -math.pi / 2
		else
			turn = d.Z > 0 and math.pi or 0
		end
	end
	local frame = center * CFrame.Angles(0, turn, 0) -- система комнаты: дверь в -Z
	local W, D = sw, sd
	if math.abs(math.sin(turn)) > 0.5 then
		W, D = sd, sw
	end

	local folder = Instance.new("Model")
	folder.Name = "Interior"
	folder.Parent = model
	local k = Kit.new(folder, frame, 1, nil)
	-- пол твёрдый, иначе ноги утопали бы в нём; к нему от земли ведёт пологий въезд (ниже, у двери)
	Kit.solid(k.box(W, 0.3, D, 0, 0.15, 0, C.wood, Mat.Planks)).Name = "Floor"

	-- проёмы на каждой из четырёх стен: «front» (-Z), «back» (+Z), «left» (-X), «right» (+X)
	local holes = { front = {}, back = {}, left = {}, right = {} }
	local function addHole(list, p, glass)
		local plo, phi = bounds(list, frame)
		local c = (plo + phi) / 2
		local fx, fz = math.abs(c.X) / (W / 2), math.abs(c.Z) / (D / 2)
		local wallName, u0, u1
		if fz >= fx then
			wallName = c.Z < 0 and "front" or "back"
			u0, u1 = plo.X, phi.X
		else
			wallName = c.X < 0 and "left" or "right"
			u0, u1 = plo.Z, phi.Z
		end
		local y0, y1 = math.max(plo.Y, glass and 1 or 0), math.min(phi.Y, H - 0.5)
		if y1 - y0 > 0.5 and u1 - u0 > 0.5 then
			table.insert(holes[wallName], { u0, u1, y0, y1 })
			return wallName, u0, u1, y0, y1
		end
		return nil
	end
	for _, p in ipairs(windows) do
		addHole({ p }, p, true)
	end
	-- генератор обычно рисует окна на стенах, а не вырезает их: тогда прорезаем свои окна в боковых и задней
	-- стенах комнаты. Изнутри (оболочка спрятана) через них видно двор, снаружи видны окна оболочки.
	if #windows == 0 then
		local wy0, wy1 = 3.2, math.min(H - 1.5, 7.2)
		local function row(list, L)
			local n = math.max(1, math.floor(L / 9))
			for i = 1, n do
				local u = -L / 2 + L * (i - 0.5) / n
				table.insert(list, { u - 1.4, u + 1.4, wy0, wy1 })
			end
		end
		row(holes.left, D)
		row(holes.right, D)
		row(holes.back, W)
	end
	-- дверной проём: под дверью оболочки, а если её нет — по центру фасада
	local dw, dh = math.max(4.4, W * 0.3), math.min(H - 1, math.max(7.5, H * 0.6))
	local du0, du1, dy1 = -dw / 2, dw / 2, dh
	if #doors > 0 then
		local plo, phi = bounds(doors, frame)
		du0 = math.clamp(math.min(plo.X, -2.2), -W / 2 + t + 0.3, -2.2)
		du1 = math.clamp(math.max(phi.X, 2.2), 2.2, W / 2 - t - 0.3)
		dy1 = math.clamp(phi.Y, 7, H - 0.5)
	end
	-- DoorArch = "x0,x1,top,depth[,spring]": настоящий проём арки в каменной стене оболочки, в стадах в осях комнаты
	-- (x от центра комнаты, top — высота, depth — на сколько плоскость створок вынесена вперёд от стены комнаты,
	-- к фасаду; spring — высота, с которой начинается полукруглый верх, без него дверь прямоугольная).
	-- Габарит части door у генератора обычно больше видимого проёма, поэтому створки делаем по арке.
	local depth = 0
	local spring = nil
	local arch = shell:GetAttribute("DoorArch")
	if type(arch) == "string" then
		local f = {}
		for v in string.gmatch(arch, "-?[%d%.]+") do
			table.insert(f, tonumber(v))
		end
		if #f >= 3 and f[2] > f[1] then
			du0 = math.clamp(f[1], -W / 2 + t + 0.3, W / 2 - t - 2)
			du1 = math.clamp(f[2], du0 + 2, W / 2 - t - 0.3)
			dy1 = math.clamp(f[3], 6, H - 0.5)
			depth = math.clamp(f[4] or 0, 0, 6)
			if f[5] then
				spring = math.clamp(f[5], 2, dy1)
			end
		end
	end
	-- стекло в окнах: невидимое, но твёрдое, чтобы через окно можно было смотреть, но не пролезть
	local function glassRow(list, alongX, c, L)
		for _, h in ipairs(list) do
			local u0, u1 = math.clamp(h[1], -L / 2, L / 2), math.clamp(h[2], -L / 2, L / 2)
			local y0, y1 = math.max(0, h[3]), math.min(H, h[4])
			if u1 - u0 > 0.05 and y1 - y0 > 0.05 then
				local g
				if alongX then
					g = k.box(u1 - u0, y1 - y0, 0.2, (u0 + u1) / 2, (y0 + y1) / 2, c, C.plaster, Mat.Plaster)
				else
					g = k.box(0.2, y1 - y0, u1 - u0, c, (y0 + y1) / 2, (u0 + u1) / 2, C.plaster, Mat.Plaster)
				end
				Kit.solid(g).Name = "Glass"
				g.Transparency = 1
				g.CastShadow = false
			end
		end
	end
	glassRow(holes.front, true, -D / 2 + t / 2, W)
	glassRow(holes.back, true, D / 2 - t / 2, W)
	glassRow(holes.left, false, -W / 2 + t / 2, D)
	glassRow(holes.right, false, W / 2 - t / 2, D)

	table.insert(holes.front, { du0, du1, 0, dy1 })

	-- цвет и материал стен изнутри: атрибуты оболочки WallColor (Color3) и WallMaterial (имя), иначе штукатурка
	local wallC = shell:GetAttribute("WallColor")
	if type(wallC) == "string" then -- из HDAssets цвет приходит строкой "r,g,b"
		local r, g, b = string.match(wallC, "(%d+),(%d+),(%d+)")
		wallC = r and Color3.fromRGB(tonumber(r), tonumber(g), tonumber(b))
	end
	-- залы главных башен на своей базе: на белой штукатурке рисунка не видно ни при какой лампе (Studio, 9939dfec)
	local own = HALL_WALLS[model:GetAttribute("Look")]
	wallC = typeof(wallC) == "Color3" and wallC or own and own[1] or C.plaster
	local wallM = Mat[tostring(shell:GetAttribute("WallMaterial"))] or own and own[2] or Mat.Plaster
	wallWithHoles(k, true, -D / 2 + t / 2, W, H, t, holes.front, wallC, wallM)
	wallWithHoles(k, true, D / 2 - t / 2, W, H, t, holes.back, wallC, wallM)
	wallWithHoles(k, false, -W / 2 + t / 2, D, H, t, holes.left, wallC, wallM)
	wallWithHoles(k, false, W / 2 - t / 2, D, H, t, holes.right, wallC, wallM)

	-- дверь: две створки на петлях у краёв проёма, в стиле здания (DoorStyle, см. DOOR_STYLES), с полукруглым верхом,
	-- если в DoorArch задано начало арки. Открываются внутрь (клиент, Interiors.client.lua): фасад оболочки толще створки,
	-- и наружу она распахивалась сквозь кладку (ilias, 27.12.2026).
	-- Нарисованную дверь оболочки убираем: мешем нельзя пользоваться как двумя створками.
	for _, p in ipairs(doors) do
		p:Destroy()
	end
	local styleName = shell:GetAttribute("DoorStyle")
	if styleName == nil and typeof(template) == "Instance" then
		styleName = RACE_DOOR[string.match(template.Name, "^(%a+)_") or ""]
	end
	local st = DOOR_STYLES[styleName] or DOOR_STYLES.oak
	local door = Instance.new("Model")
	door.Name = "Door"
	-- дверь должна приезжать клиенту целиком (при подгрузке карты по расстоянию детали иначе приходят порознь)
	pcall(function()
		door.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	end)
	door.Parent = model
	local zc = -D / 2 + t / 2 - depth
	local mid = (du0 + du1) / 2
	local half = (du1 - du0) / 2
	local sp = spring or dy1
	-- верх проёма над точкой x: прямо до начала арки, дальше по полуэллипсу до dy1
	local function topAt(x)
		local u = math.clamp(math.abs(x - mid) / half, 0, 1)
		return sp + (dy1 - sp) * math.sqrt(1 - u * u)
	end
	for _, leafInfo in ipairs({ { "LeafL", du0, mid, 1 }, { "LeafR", mid, du1, -1 } }) do
		local a, b, dir = leafInfo[2], leafInfo[3], leafInfo[4]
		local leaf = Instance.new("Model")
		leaf.Name = leafInfo[1]
		leaf.Parent = door
		local dk = Kit.new(leaf, frame, 1, nil)
		local lw = b - a
		if st.grate then
			-- решётка: вертикальные и поперечные прутья, сквозь неё видно комнату
			local n = math.max(2, math.floor(lw / 0.75 + 0.5))
			for i = 0, n do
				local x = a + 0.12 + (lw - 0.24) * i / n
				local h = topAt(x) - 0.05
				dk.box(0.24, h, 0.24, x, h / 2, zc, st.leaf, st.leafMat)
			end
			for _, y in ipairs({ 0.6, sp * 0.45, sp * 0.85 }) do
				Kit.noShadow(dk.box(lw - 0.1, 0.26, 0.3, (a + b) / 2, y, zc, st.strap, st.strapMat))
			end
		else
			-- доски по ширине створки, каждая своей высоты: так верх повторяет арку
			local n = math.max(2, math.ceil(lw / 0.7))
			for i = 0, n - 1 do
				local x0 = a + 0.03 + (lw - 0.06) * i / n
				local x1 = a + 0.03 + (lw - 0.06) * (i + 1) / n
				local h = math.max(topAt(x0), topAt(x1)) - 0.05 -- верх доски заходит за раму арки, щелей под аркой нет
				local pc = (i % 2 == 0) and st.leaf or st.leaf:Lerp(Color3.new(0, 0, 0), 0.08)
				dk.box(x1 - x0, h, 0.34, (x0 + x1) / 2, h / 2, zc, pc, st.leafMat)
			end
			for _, y in ipairs({ sp * 0.2, sp * 0.62 }) do
				Kit.noShadow(dk.box(lw - 0.2, st.strapW, 0.42, (a + b) / 2, y, zc, st.strap, st.strapMat))
			end
			-- кромка у середины, где сходятся створки: заходит за середину на 0,02 и на всю высоту, иначе между
			-- створками видна сквозная щель (Studio, eb7dfaf)
			local ex = (dir == 1) and (b - 0.13) or (a + 0.13)
			local eh = topAt(ex) - 0.05
			Kit.noShadow(dk.box(0.3, eh, 0.4, ex, eh / 2, zc, st.edge, st.leafMat))
		end
		-- кольцо-ручка с обеих сторон
		local hx = (dir == 1) and (b - 0.8) or (a + 0.8)
		for _, dz in ipairs({ -0.26, 0.26 }) do
			Kit.noShadow(dk.tube(0.7, 0.1, hx, math.min(sp * 0.55, 3.4), zc + dz, st.ring, Mat.Metal, 90, 0, 0))
		end
		for _, d in ipairs(leaf:GetDescendants()) do
			if d:IsA("BasePart") then
				d.CanQuery = true -- камера упирается в закрытую дверь, а не пролетает сквозь неё
				-- открывает дверь клиент, сервер об этом не знает: твёрдая створка не пускала бы удары и заряды посоха
				-- через открытую на экране дверь (Sight; отчёт dot 403). Герой в неё и так не упирается (Interiors.client)
				d.CanCollide = false
			end
		end
		-- петля у внутренней грани створки: открытая на 90° она целиком стоит в проёме, у его края, и стен не касается
		leaf:SetAttribute("Hinge", frame * CFrame.new((dir == 1) and a or b, 0, zc + 0.22))
		leaf:SetAttribute("Dir", -dir)
	end
	door:SetAttribute("Center", (frame * CFrame.new(mid, 3, zc)).Position)
	-- У оболочки настоящий арочный проём (depth до 0.5): рамы нет, а стену комнаты вырезали прямоугольником,
	-- поэтому углы над аркой закрываем цветом стены
	if depth <= 0.5 and spring and spring < dy1 - 0.2 then
		local n = 16
		for i = 0, n - 1 do
			local x0 = du0 + (du1 - du0) * i / n
			local x1 = du0 + (du1 - du0) * (i + 1) / n
			local y = math.min(topAt(x0), topAt(x1))
			local h = dy1 - y
			if h > 0.05 then
				Kit.solid(k.box(x1 - x0, h, t, (x0 + x1) / 2, y + h / 2, -D / 2 + t / 2, wallC, wallM)).Name = "Wall"
			end
		end
	end
	-- Если створки вынесены вперёд (depth > 0.5), значит у оболочки нет сквозного проёма: ставим раму в стиле
	-- здания (закрывает края нарисованной двери) и облицовку прохода от створок до стены комнаты. Сквозь
	-- открытую дверь видно проход и комнату, а не глухую стену оболочки.
	local sill = -D / 2 -- передний край пола или порога
	if depth > 0.5 then
		local fc, fm = st.frame, st.frameMat
		local fw = st.frameW
		local zf = st.inside and zc + 0.55 or zc - 0.2 -- inside: лицо рамы за мешем фасада
		for _, x in ipairs({ du0 - fw / 2, du1 + fw / 2 }) do
			Kit.solid(k.box(fw, sp + 0.1, 0.9, x, (sp + 0.1) / 2, zf, fc, fm)).Name = "DoorFrame"
		end
		if spring and spring < dy1 - 0.2 then
			-- арка из клиньев по полуэллипсу и заполнение углов над створками
			local seg = 9
			for i = 0, seg - 1 do
				local a0, a1 = math.pi * i / seg, math.pi * (i + 1) / seg
				local function pt(ang, grow)
					return mid + math.cos(ang) * (half + grow), sp + math.sin(ang) * (dy1 - sp + grow)
				end
				local x0, y0 = pt(a0, fw / 2)
				local x1, y1 = pt(a1, fw / 2)
				local len = math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2) + 0.15
				local ang = math.deg(math.atan2(y1 - y0, x1 - x0))
				Kit.solid(k.box(len, fw, 0.9, (x0 + x1) / 2, (y0 + y1) / 2, zf, fc, fm, 0, 0, ang)).Name = "DoorFrame"
			end
			local n = 16
			for i = 0, n - 1 do
				local x0 = du0 + (du1 - du0) * i / n
				local x1 = du0 + (du1 - du0) * (i + 1) / n
				local y = math.min(topAt(x0), topAt(x1))
				local h = dy1 + 0.1 - y
				if h > 0.05 then
					Kit.noShadow(k.box(x1 - x0 + 0.02, h, 0.3, (x0 + x1) / 2, y + h / 2, zc + 0.05, fc, fm)).Name = "DoorFrame"
				end
			end
		else
			Kit.solid(k.box(du1 - du0 + fw * 2, fw, 0.9, mid, dy1 + fw / 2, zf, fc, fm)).Name = "DoorFrame"
		end
		-- облицовка прохода: боковины, перемычка и порог
		local zl0, zl1 = zc + 0.17, -D / 2 + t
		local len = zl1 - zl0
		if len > 0.1 then
			local zm = (zl0 + zl1) / 2
			for _, x in ipairs({ du0 - 0.15, du1 + 0.15 }) do
				Kit.solid(k.box(0.3, dy1, len, x, dy1 / 2, zm, fc, fm)).Name = "DoorLining"
			end
			Kit.solid(k.box(du1 - du0 + 0.6, 0.3, len, mid, dy1 + 0.15, zm, fc, fm)).Name = "DoorLining"
			Kit.solid(k.box(du1 - du0, 0.3, len + 0.3, mid, 0.15, zm, fc, fm)).Name = "DoorSill"
			sill = zl0 - 0.15
		end
	end
	-- въезд от -0,5 (низ плиты площадки) до 0,3 (верх пола и порога): на ступеньке герой с короткими ногами застревал
	HDModels.ramp(k, du1 - du0, mid, sill - 3.6, -0.5, sill, 0.3)
	-- камера Roblox считает преградой твёрдые непрозрачные детали, которые видны запросам: стены, пол,
	-- потолок, рама и облицовка. Так камера внутри упирается в потолок и не вылетает сквозь крышу.
	for _, d in ipairs(folder:GetDescendants()) do
		if d:IsA("BasePart") and d.CanCollide then
			d.CanQuery = true
		end
	end

	-- балки под потолком и потолок: твёрдый, чтобы изнутри не выпрыгнуть на крышу
	for _, x in ipairs({ -W / 4, W / 4 }) do
		Kit.noShadow(k.box(0.5, 0.6, D - 2 * t, x, H - 0.3, 0, C.woodDark, Mat.Wood)).Name = "Ceiling"
	end
	local ceiling = Kit.solid(k.box(W, 0.4, D, 0, H + 0.2, 0, C.woodDark, Mat.Wood))
	ceiling.Name = "Ceiling"
	ceiling.CanQuery = true -- преграда для камеры (см. выше)
	-- тёплый свет, чтобы внутри не было темно
	local lamp = Kit.noShadow(k.box(0.6, 0.6, 0.6, 0, H - 1, 0, C.glow, Mat.Neon))
	lamp.Name = "Lamp"
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 200, 140)
	light.Range = math.max(W, D) * 1.1
	light.Brightness = 1.6
	light.Shadows = true
	light.Parent = lamp
	-- мебель: шаблон из Studio или функция, которая расставляет её сама (дома двора, Visuals/Furnish)
	if type(template) == "function" then
		local m = Instance.new("Model")
		m.Name = "Furniture"
		m.Parent = folder
		template(Kit.new(m, frame, 1, nil), W, H, D)
	else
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
		m:PivotTo(frame)
		m.Name = "Furniture"
		m.Parent = folder
	end
	-- своя база: в светлых залах главных башен лампы выбеливали стены, а у Детей Полуночи ещё и экспозиция ночная
	-- (Studio, 2009a932, e2158660). Первые секунды, пока движок не досчитал лампы, зал освещён только небом, на это числа не влияют
	local look = tostring(model:GetAttribute("Look"))
	local dim = look == "Kingdom_Citadel" and 0.65 or look == "Temple_Citadel" and 0.42 or 1
	local most = look == "Midnight_Citadel" and 0.18 or string.match(look, "^Midnight_") and 0.5 or math.huge
	if dim < 1 or most < math.huge then
		for _, d in ipairs(folder:GetDescendants()) do
			if d:IsA("PointLight") then
				d.Brightness = math.min(d.Brightness * dim, most)
			end
		end
	end
	-- клиенту: где комната и какого она размера. Метка HDInterior — для домов, которые стоят не в Arena (двор замка)
	model:SetAttribute("Interior", true)
	model:SetAttribute("InteriorFrame", frame)
	model:SetAttribute("InteriorSize", Vector3.new(W, H, D))
	pcall(function()
		game:GetService("CollectionService"):AddTag(model, "HDInterior")
	end)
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

-- Искры вокруг гиганта: видно издалека, что идёт не рядовой боец
local EMBER = {
	Midnight = Color3.fromRGB(110, 255, 140),
	Kingdom = Color3.fromRGB(255, 196, 80),
	Temple = Color3.fromRGB(90, 245, 225),
	Pirates = Color3.fromRGB(255, 130, 50),
}
local function embers(model, origin, root, height, color)
	local box = Kit.newPart(model, Vector3.new(height * 0.5, height * 0.5, height * 0.6), origin * CFrame.new(0, height * 0.45, 0), color)
	box.Name = "Embers"
	box.Transparency = 1
	box.Anchored = false
	box.Massless = true
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = root
	weld.Part1 = box
	weld.Parent = box
	local p = Instance.new("ParticleEmitter")
	p.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	p.Color = ColorSequence.new(color)
	p.LightEmission = 1
	p.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 0) })
	p.Lifetime = NumberRange.new(0.8, 1.4)
	p.Rate = 9
	p.Speed = NumberRange.new(1, 3)
	p.SpreadAngle = Vector2.new(25, 25)
	p.Parent = box
end

-- Собирает HD-юнита. look — облик (3 — гигант), race — раса модели. Возвращает невидимую корневую деталь и модель, как Units.build.
-- Суставы (J_Body, J_LegL, J_ArmR...) те же, что у старых моделей, поэтому анимации BattleFX работают без правок.
function HDModels.unit(e, rootCFrame, parent, ConfigTable, template, look, race)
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
	local giantTop = look == 3 and ConfigTable.Army.giantTop
	if giantTop then
		height = math.min(height, giantTop)
	end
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
	-- у тяжёлых и гигантов флаг крупнее вместе с ними: по нему видно, чей боец
	local grow = math.max(1, height / (cls.size[2] * 1.12 * scale))
	local top = height * (1.25 - 0.1 * (math.min(grow, 2.5) - 1)) / scale
	-- у зверя сзади хвост, у всадника круп: древко стоит на спине и ходит вслед за ней (клиент двигает сустав Flag)
	local spine = model:FindFirstChildWhichIsA("Bone", true) and Grounding.back(GroundRigs, tostring(race) .. "_" .. e.class, look)
	if spine then
		local x, y, z = spine.X * height / scale, spine.Y * height / scale, spine.Z * height / scale
		local sink = 0.04 * height / scale -- низ древка утоплен в спину
		top = math.max(top, y + 0.3 * height / scale)
		if giantTop then
			top = math.min(top, (giantTop + 0.5) / scale) -- и флаг гиганта проходит под перемычкой ворот
		end
		teamFlag(k.joint("Flag", x, y, z), e.side, x, z, y - sink, top, 0.9 * grow, e.rank)
	else
		teamFlag(k, e.side, 0, back, height * 0.45 / scale, top, 0.9 * grow, e.rank)
	end
	model:SetAttribute("Top", height) -- рост с рогами и шипами: над ним сервер вешает полоску здоровья
	if look == 3 then
		embers(model, origin, root, height, EMBER[race] or Kit.C.glow)
	end

	model.Parent = parent
	return root, model
end

------------------------------------------------------------------
-- Модели из облака (Meshy и т. п.), загруженные в Roblox по API
------------------------------------------------------------------

-- Список в ReplicatedStorage.Shared.HDAssets: имя → { id = номер ассета, yaw = поворот }.
-- Его пишет tools/hdcloud/hdcloud.py после загрузки. На старте сервера модели скачиваются
-- и кладутся в ServerStorage.HDModels под своими именами, дальше всё работает как с моделями из Studio.
-- Модель, которая уже лежит в папке (положена в Studio), не заменяется.
local BASE_ONLY = { Home_ = true, Isle_ = true, Work_ = true, Night_ = true, Lotus_ = true, Haven_ = true, Arena_ = true, Desk_ = true } -- модели только для своих баз и для Арены
function HDModels.loadAssets()
	if not enabled() then
		return 0
	end
	local okList, list = pcall(function()
		return require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("HDAssets"))
	end)
	if not okList or type(list) ~= "table" or next(list) == nil then
		return 0
	end
	local okIns, InsertService = pcall(game.GetService, game, "InsertService")
	if not okIns or not InsertService then
		return 0
	end
	local folder = ServerStorage:FindFirstChild("HDModels")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "HDModels"
		folder.Parent = ServerStorage
	end
	-- Модели грузятся параллельно; мир ждёт их не дольше HDLoadTimeout секунд (по умолчанию 20).
	-- Что не успело, строится старым способом из деталей, а подъехавшие позже шаблоны пригодятся
	-- юнитам, которые появляются уже во время матча.
	local loaded, pending = 0, 0
	local ARENA_RETRY = { 5, 15, 40, 90 } -- через сколько секунд пробовать снова
	local function hasParts(container) -- пустой или битый ассет приходит без единой детали
		return container:IsA("BasePart") or container:FindFirstChildWhichIsA("BasePart", true) ~= nil
	end
	local function loadOne(name, entry, id)
		local ok, container = pcall(InsertService.LoadAsset, InsertService, id)
		if not (ok and container and hasParts(container)) and string.sub(name, 1, 6) == "Arena_" then
			-- залы Арены ждут все свои модели: одна неудача оставляла их простыми до перезапуска (отчёт dot 339). Мир повторов не ждёт
			pending -= 1
			for _, wait in ipairs(ARENA_RETRY) do
				task.wait(wait)
				if ok and container then
					container:Destroy() -- пришёл пустым
				end
				ok, container = pcall(InsertService.LoadAsset, InsertService, id)
				if ok and container and hasParts(container) then
					break
				end
			end
			pending += 1
		end
		if ok and container then
			local kids = container:GetChildren()
			local m = #kids == 1 and kids[1] or container
			-- шаблон без единой детали (пустой или битый ассет) в папку не кладём
			if not hasParts(m) then
				warn("HDModels: в ассете " .. tostring(id) .. " для " .. name .. " нет деталей")
				container:Destroy()
			elseif not folder:FindFirstChild(name) then
				m.Name = name
				if type(entry) == "table" then
					if entry.yaw then
						m:SetAttribute("Yaw", entry.yaw)
					end
					if entry.height then
						m:SetAttribute("Height", entry.height)
					end
					for key, value in pairs(entry.attrs or {}) do -- RoomRect, DoorArch и другие атрибуты оболочки
						m:SetAttribute(key, value)
					end
				end
				m.Parent = folder
				if m ~= container then
					container:Destroy()
				end
				loaded += 1
			else
				container:Destroy()
			end
		else
			warn("HDModels: не удалось загрузить ассет " .. tostring(id) .. " для " .. name .. ": " .. tostring(container))
		end
		pending -= 1
	end
	-- Модели своих баз нужны позже, когда игрок зайдёт на базу: мир их не ждёт, они грузятся следом
	local later = {}
	local function start(name, entry)
		local id = type(entry) == "table" and tonumber(entry.id) or tonumber(entry)
		if id and id > 0 and not folder:FindFirstChild(name) then
			pending += 1
			task.spawn(loadOne, name, entry, id)
		end
	end
	for name, entry in pairs(list) do
		if string.sub(name, 1, 5) == "Look_" then
			continue -- другие облики зданий своего замка: грузит HomeBase.LookStock, когда замок построен
		elseif BASE_ONLY[string.match(name, "^%a+_") or ""] then
			later[name] = entry
		else
			start(name, entry)
		end
	end
	local timeout = tonumber(Config and Config.Graphics and Config.Graphics.HDLoadTimeout) or 20
	local deadline = os.clock() + timeout
	while pending > 0 and os.clock() < deadline do
		task.wait(0.1)
	end
	if pending > 0 then
		warn("HDModels: не дождались " .. pending .. " моделей за " .. timeout .. " с, они встанут старыми")
	end
	for name, entry in pairs(later) do
		start(name, entry)
	end
	return loaded
end

-- Догрузить одну модель из списка HDAssets, если её ещё нет. Ждёт ответа Roblox. true — модель есть
function HDModels.fetch(name)
	local folder = enabled() and ServerStorage:FindFirstChild("HDModels")
	if not folder then
		return false
	end
	local entry = require(Shared:WaitForChild("HDAssets"))[name]
	for _, wait in ipairs({ 0, 5, 15, 40 }) do
		if folder:FindFirstChild(name) then
			return true
		elseif not entry then
			return false
		end
		if wait > 0 then
			task.wait(wait)
		end
		local ok, container = pcall(function()
			return game:GetService("InsertService"):LoadAsset(entry.id)
		end)
		if ok and container and container:FindFirstChildWhichIsA("BasePart", true) and not folder:FindFirstChild(name) then
			local kids = container:GetChildren()
			local m = #kids == 1 and kids[1] or container
			m.Name = name
			if entry.yaw then
				m:SetAttribute("Yaw", entry.yaw)
			end
			m.Parent = folder
		elseif ok and container then
			container:Destroy()
		end
	end
	return folder:FindFirstChild(name) ~= nil
end

------------------------------------------------------------------
-- Мелкие объекты мира: деревья, камни, изгороди, лодки
------------------------------------------------------------------

-- Габарит каждого объекта у старой модели из деталей (ширина, высота, длина вдоль «вперёд»).
-- HD-модель вписывается в него с тем же масштабом, что и старая.
HDModels.PropBox = {
	Oak = { 16, 21, 16 },
	Pine = { 10.5, 27, 10.5 },
	Birch = { 8, 18, 8 },
	DeadTree = { 8, 12, 8 },
	Bush = { 5, 3.2, 5 },
	Rocks = { 6, 3, 6 },
	Stump = { 3.5, 1.6, 3.5 },
	Log = { 2, 2.2, 8 },
	Fence = { 6.6, 3.2, 0.6 },
	Rowboat = { 3.2, 1.6, 9 },
	-- карта вне замка
	Flowers = { 3, 1.6, 3 },
	Reeds = { 2.8, 5, 2.8 },
	Mushrooms = { 2, 1.3, 2 },
	Signpost = { 4.5, 7.4, 4.5 },
	LampPost = { 3, 10, 4.5 },
	Milestone = { 1.6, 3.4, 1.2 },
	Shrine = { 3.4, 5.9, 3.4 },
	Scarecrow = { 5, 8.2, 1.5 },
	HayBale = { 3.2, 3.2, 3.6 },
	Haystack = { 5, 5.2, 5 },
	Cart = { 6, 4, 13.5 },
	Well = { 5, 8, 5 },
	-- декор баз (обычно ставится через propAt со своим габаритом)
	Barrel = { 1.8, 2.4, 1.8 },
	Crate = { 2, 2, 2 },
	HayBlock = { 1.6, 1, 1 },
	WeaponRack = { 5.4, 6.8, 1.2 },
}

-- Ставит копию шаблона в рамку k, вписав её в габарит box = { ширина, высота, длина } (с учётом k.scale).
-- Возвращает модель или nil.
local function placeFit(template, k, box)
	local m, parts = cloneClean(template)
	if #parts == 0 then
		m:Destroy()
		return nil
	end
	local e = extents(parts, m)
	local yaw = tonumber(m:GetAttribute("Yaw")) or 0
	if math.abs(math.cos(math.rad(yaw))) < 0.5 then
		e = Vector3.new(e.Z, e.Y, e.X)
	end
	local h = tonumber(m:GetAttribute("Height")) or box[2]
	-- по высоте и по самой длинной стороне в плане: так не важно, вдоль какой оси генератор положил бревно
	local s = math.min(h / math.max(e.Y, 0.05), math.max(box[1], box[3]) / math.max(e.X, e.Z, 0.05)) * (k.scale or 1)
	for _, p in ipairs(parts) do
		p.CanCollide = false
	end
	scaleAndPlace(m, parts, s, k.origin)
	m.Parent = k.parent
	return m
end

-- Вместо старой модели ставит HD-модель «Prop_Что» (или один из вариантов «Prop_Что_2», «Prop_Что_3»...)
-- в точку набора k. boxOverride заменяет габарит из PropBox (например, для крупных валунов).
-- Возвращает true, если поставила; тогда старую модель строить не нужно.
function HDModels.prop(k, what, rng, boxOverride)
	-- у юнитов и осадных машин детали приварены к корню и двигаются: туда HD-мелочь не ставим
	if k.root or not enabled() then
		return false
	end
	local folder = ServerStorage:FindFirstChild("HDModels")
	if not folder then
		return false
	end
	local variants = {}
	local first = folder:FindFirstChild("Prop_" .. what)
	if first then
		table.insert(variants, first)
	end
	local i = 2
	while true do
		local v = folder:FindFirstChild("Prop_" .. what .. "_" .. i)
		if not v then
			break
		end
		table.insert(variants, v)
		i += 1
	end
	if #variants == 0 then
		return false
	end
	local pick = 1
	if #variants > 1 then
		if rng then
			pick = rng:NextInteger(1, #variants)
		else
			-- без генератора вариант выбирается по месту: соседние бочки разные, а при перестройке те же
			local p = k.origin.Position
			pick = math.floor(math.abs(p.X * 7.31 + p.Z * 3.17)) % #variants + 1
		end
	end
	return placeFit(variants[pick], k, boxOverride or HDModels.PropBox[what] or { 4, 4, 4 }) ~= nil
end

-- Шаблон по полному имени (например, «Altar_Kingdom») вписывается в габарит box = { ширина, высота, длина }
-- и ставится серединой подошвы в origin, лицом в -Z origin. Детали не сталкиваются и не ловят лучи:
-- столкновения и места для игры остаются у старой модели. Возвращает модель или nil.
function HDModels.fitNamed(name, origin, box, parent)
	if not enabled() then
		return nil
	end
	local folder = ServerStorage:FindFirstChild("HDModels")
	local template = folder and folder:FindFirstChild(name)
	if not template then
		return nil
	end
	return placeFit(template, { origin = origin, parent = parent }, box)
end

-- Модель, у которой известны точные размеры (существа лагерей, Shared/CreepShapes): копия шаблона получает высоту
-- shape.size[2] × scale, а центр её габарита встаёт в точку shape.center × scale рамки frame, лицом в -Z frame.
-- Возвращает модель без родителя и список её деталей или nil. Детали закреплены: приваривает их тот, кто зовёт.
function HDModels.fitExact(name, frame, shape, scale)
	if not enabled() then
		return nil
	end
	local folder = ServerStorage:FindFirstChild("HDModels")
	local template = folder and folder:FindFirstChild(name)
	if not template then
		return nil
	end
	local m, parts = cloneClean(template)
	if #parts == 0 then
		m:Destroy()
		return nil
	end
	local size, c = shape.size, shape.center
	local s = size[2] * scale / math.max(extents(parts, m).Y, 0.05)
	scaleAndPlace(m, parts, s, frame * CFrame.new(c[1] * scale, (c[2] - size[2] / 2) * scale, c[3] * scale))
	local meshes = 0
	for _, p in ipairs(parts) do
		meshes += p:IsA("MeshPart") and 1 or 0
	end
	m:SetAttribute("Meshes", meshes) -- игрок ждёт их все, прежде чем спрятать запасной вид (CreepLoad)
	return m, parts
end

-- Трость огра: отдельная модель в правом кулаке. body — его туловище, hd — надетая модель. Держит её Motor6D «Cane»
-- (C0 — место в кулаке стоящего), а в бою и на Арене двигает клиент (OgrePose). Приехала позже огра — вложится сама.
local IN_FIST = CFrame.Angles(0, 0, math.asin(0.3)) * CFrame.Angles(-math.pi / 2, 0, 0)
function HDModels.ogreCane(hd, body, scale, try)
	local rest = CFrame.new(Vector3.new(6.15, -1.85, 0.6) * scale) * IN_FIST
	local m, parts = HDModels.fitExact("Creep_OgreCane", body.CFrame * rest, require(Shared:WaitForChild("CreepShapes")).Creep_OgreCane, scale)
	if not m then
		if enabled() and (try or 0) < 30 then
			task.delay(2, function()
				if hd.Parent and body.Parent then
					HDModels.ogreCane(hd, body, scale, (try or 0) + 1)
				end
			end)
		end
		return
	end
	for _, p in ipairs(parts) do
		local j = Instance.new("Motor6D")
		j.Name = "Cane"
		j.Part0, j.Part1 = body, p
		j.C0 = rest
		j.C1 = p.CFrame:Inverse() * body.CFrame * rest
		j.Parent = p
		p.Name = "Cane"
		p.Massless, p.Anchored, p.CastShadow = true, false, false
		p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
		p.Parent = hd
	end
	m:Destroy()
end

-- Копия модели name без подгонки под старую: рост height (или самая большая сторона across) в студах, подошва в frame,
-- лицом в его -Z. Точка опоры модели — frame, сдвинутый вперёд на fwd (доля роста). Нет модели — nil.
function HDModels.actor(name, frame, size, fwd)
	local folder = enabled() and ServerStorage:FindFirstChild("HDModels")
	local template = folder and folder:FindFirstChild(name)
	if not template then
		return nil
	end
	local m, parts = cloneClean(template)
	if #parts == 0 then
		m:Destroy()
		return nil
	end
	local e = extents(parts, m)
	local now = size.across and math.max(e.X, e.Y, e.Z) or e.Y
	scaleAndPlace(m, parts, (size.across or size.height) / math.max(now, 0.01), frame)
	m.PrimaryPart = nil -- двигать модель будут за точку опоры, а не за середину детали
	m.WorldPivot = frame * CFrame.new(0, 0, -(fwd or 0) * (size.height or 0))
	return m
end

-- Декор замков рас из Tripo («Раса_Что»): { ширина, высота, глубина } в стадах при s = 1, лицом в -Z.
-- Высота задаёт размер модели, ширина и глубина нужны невидимой коробке, о которую можно споткнуться.
HDModels.Decor = {
	Kingdom_Brazier = { 3.7, 5, 3.7 },
	Kingdom_Altar = { 5.9, 4.7, 3.9 },
	Kingdom_Anvil = { 3, 4, 2.4 },
	Kingdom_Bunk = { 6.7, 6.4, 4 },
	Kingdom_Campfire = { 8.2, 4.6, 7.6 },
	Kingdom_Candelabrum = { 1.6, 6, 1.6 },
	Kingdom_Catapult = { 7.9, 8.6, 7.6 },
	Kingdom_Counter = { 8.3, 4, 2.7 },
	Kingdom_Dummy = { 4.5, 6.6, 3.4 },
	Kingdom_Fireplace = { 5.6, 8, 3.5 },
	Kingdom_Forge = { 8.4, 8.6, 5.5 },
	Kingdom_Pew = { 4.2, 2.9, 1.8 },
	Kingdom_RoundTable = { 4.4, 3.6, 4.4 },
	Kingdom_Shelf = { 5.1, 6.6, 2.3 },
	Kingdom_Stool = { 1.7, 1.9, 1.7 },
	Kingdom_Supplies = { 6.8, 4, 6.2 },
	Kingdom_Target = { 4.4, 6.4, 5.7 },
	Kingdom_Tent = { 11.8, 8.4, 11.1 },
	Kingdom_TentRed = { 11.8, 8.4, 11.1 },
	Kingdom_Throne = { 5.1, 8, 4.8 },
	Kingdom_WarTable = { 8.2, 4.2, 5.7 },
	Kingdom_YardLamp = { 5, 9, 2.1 },
	Midnight_Brazier = { 3.5, 5.26, 3.5 },
	Midnight_Alchemy = { 7.4, 5, 3.9 },
	Midnight_Campfire = { 7.3, 5.4, 4.8 },
	Midnight_Candelabrum = { 4.1, 6.2, 2.8 },
	Midnight_Coil = { 5.9, 7.6, 5.7 },
	Midnight_Cot = { 4.1, 4.9, 7 },
	Midnight_Dummy = { 5.3, 7, 3.3 },
	Midnight_Fireplace = { 6.8, 8.4, 4.4 },
	Midnight_Forge = { 8.2, 9, 6.2 },
	Midnight_Gargoyle = { 4, 7.6, 4.9 },
	Midnight_Shelf = { 4.6, 7.4, 3.3 },
	Midnight_Supplies = { 6.1, 4.6, 5.2 },
	Midnight_Target = { 4.1, 6.6, 4.5 },
	Midnight_Tent = { 10.3, 8.6, 7.8 },
	Midnight_Throne = { 6, 9, 4.9 },
	Midnight_WarTable = { 7.1, 3.7, 5.3 },
	Midnight_YardLamp = { 6.2, 9, 2.4 },
	Pirates_Brazier = { 3.4, 4.62, 3.5 },
	Pirates_Bunk = { 8.2, 7.4, 4 },
	Pirates_Campfire = { 8.1, 3.7, 8.1 },
	Pirates_Candelabrum = { 4.6, 6.4, 3.5 },
	Pirates_Counter = { 7.7, 5, 3.9 },
	Pirates_Dummy = { 4.5, 6.2, 4.5 },
	Pirates_Figurehead = { 5.9, 8.4, 3.8 },
	Pirates_Forge = { 8, 8.6, 8.7 },
	Pirates_Shelf = { 5.3, 6.4, 1.8 },
	Pirates_Stool = { 2.3, 2.6, 2.4 },
	Pirates_Stove = { 7.8, 7.4, 7 },
	Pirates_Supplies = { 6.7, 2.6, 6.6 },
	Pirates_Table = { 4.4, 3.6, 4.5 },
	Pirates_Target = { 5.4, 5.9, 5.2 },
	Pirates_Tent = { 10.5, 8.6, 9.1 },
	Pirates_Throne = { 7.6, 9, 7.4 },
	Pirates_WarTable = { 6.9, 4.4, 7.8 },
	Pirates_YardLamp = { 5.5, 9, 5.1 },
	Plaza_Treasure = { 7.2, 5.4, 5.4 },
	Prop_Chest = { 3, 2.2, 2 },
	Prop_WeaponRack = { 5.4, 6.8, 1.2 },
	Temple_Brazier = { 3.4, 4.91, 3.5 },
	Temple_Bed = { 4.9, 3.5, 5.9 },
	Temple_Bonsai = { 5.2, 5.4, 2.5 },
	Temple_Campfire = { 7.9, 6.6, 6.2 },
	Temple_Candelabrum = { 2.5, 6.4, 3.4 },
	Temple_Censer = { 5.5, 7, 4.4 },
	Temple_Counter = { 8.5, 4.4, 2.5 },
	Temple_Dummy = { 3.7, 7, 3.8 },
	Temple_Forge = { 9.4, 8, 4.9 },
	Temple_Gong = { 8.9, 8, 3.4 },
	Temple_Shelf = { 7.5, 7.6, 3.1 },
	Temple_Supplies = { 7.4, 4.6, 5.1 },
	Temple_Target = { 5.7, 6, 4.4 },
	Temple_TeaTable = { 9.4, 2.6, 9.4 },
	Temple_Tent = { 8.3, 9, 7.7 },
	Temple_Throne = { 7, 9, 7.7 },
	Temple_WarTable = { 7.5, 4.8, 5.7 },
	Temple_YardLamp = { 3.9, 9, 3.9 },
}

-- Загружено ли больше половины моделей из списка. Если какой-то одной нет, комната остаётся новой, просто без этого
-- предмета (HDModels.decor его пропустит); если нет почти ничего, вызывающий ставит старую мебель
function HDModels.hasDecor(names)
	local folder = enabled() and ServerStorage:FindFirstChild("HDModels")
	if not folder then
		return false
	end
	local n = 0
	for _, name in ipairs(names) do
		if folder:FindFirstChild(name) then
			n += 1
		end
	end
	return n * 2 > #names
end

-- Ставит предмет декора серединой подошвы в точку (x, y, z) рамки k, повёрнутым на yaw, в s раз больше обычного.
-- solid — сквозь предмет не пройти: форма из Solids (палатки), а если её нет, невидимая коробка по габариту.
-- Нет модели — nil.
function HDModels.decor(k, name, x, y, z, yaw, s, solid)
	local size = HDModels.Decor[name]
	if k.root or not size then
		return nil
	end
	local at = k.sub(x, y, z, 0, yaw or 0, 0, s or 1)
	local m = HDModels.actor(name, at.origin, { height = size[2] * at.scale })
	if not m then
		return nil
	end
	m.Parent = k.parent
	m:SetAttribute("Furn", true) -- мебель: другой интерьер её прячет (LookDraw)
	if solid and Solids.add(k.parent, name, at.origin, size[2] * at.scale) == 0 then
		local body = Kit.solid(at.box(size[1] * 0.9, size[2], size[3] * 0.9, 0, size[2] / 2, 0, Kit.C.white, Kit.Mat.Smooth))
		body.Transparency = 1
		body.CastShadow = false
		body.CanQuery = false -- невидимое не должно упирать в себя камеру
		body.Name = "Body"
		body:SetAttribute("Furn", true)
	end
	return m
end

-- То же, но в точке (x, y, z) рамки k с поворотом yaw и масштабом s; box — габарит старой мелочи при s = 1
function HDModels.propAt(k, what, x, y, z, yaw, box, s, rng)
	if k.root or not enabled() then
		return false
	end
	return HDModels.prop(k.sub(x, y, z, 0, yaw or 0, 0, s or 1), what, rng, box)
end

-- Здание на площадке двора: шаблон «Раса_Что» (например, Kingdom_Stable) вписывается в площадку w × d
-- и в высоту height, стоит на плите (y = 0.5), рядом флаг команды. Внутрь не войти: сквозь здание не пройти
-- благодаря невидимой коробке. Возвращает true, если поставило.
function HDModels.plot(k, race, what, w, d, height, side)
	if k.root then
		return false
	end
	local template = HDModels.find(race, what)
	if not template then
		return false
	end
	local base = k.sub(0, 0.5, 0, 0, 0, 0)
	local m = placeFit(template, base, { w * 0.85, height, d * 0.85 })
	if not m then
		return false
	end
	local body = Kit.solid(base.box(w * 0.6, height * 0.6, d * 0.6, 0, height * 0.3, 0, Kit.C.white, Kit.Mat.Smooth))
	body.Transparency = 1
	body.CastShadow = false
	teamFlag(base, side, -w / 2 + 1, -d / 2 + 1, 0, height * 0.7, w * 0.15, 0)
	return true
end

------------------------------------------------------------------
-- Дома двора из облака: в росте игрока, некоторые с комнатой и дверью
------------------------------------------------------------------

-- Поворот облачной модели. Meshy рисует фасад в +Z glTF, а по стандарту glTF это и есть «перед» модели;
-- импорт Roblox переводит его в перед Roblox (-Z), поэтому облачные бойцы и так идут лицом вперёд.
-- Если когда-нибудь окажется, что дома стоят задом к двору, достаточно поставить здесь 180.
-- Атрибут Yaw у шаблона (из HDAssets) главнее.
HDModels.CloudYaw = 0

-- Ставит облачное здание «Раса_Что» на площадку двора. k — набор площадки: (0, 0, 0) в центре плиты,
-- вход смотрит в -Z (во двор). w, d — ширина и глубина площадки. spec:
--   height  — высота всей модели в стадах (так здание выходит в масштабе игрока, а не втиснутым в коробку);
--   shift   — { x, z }: сдвиг габарита модели, чтобы середина стен (а не крыши с навесами) пришлась на центр плиты;
--   room    — если есть, внутри делается комната с настоящей дверью (HDModels.room). Поля: rect (RoomRect),
--             roomHeight (RoomHeight), door (DoorArch), furnish (функция мебели из Visuals/Furnish), walls ({ цвет, материал });
--   body    — { ширина, высота, глубина } невидимой коробки, сквозь которую нельзя пройти (у зданий без комнаты);
--   solids  — вместо body: список коробок { ширина, высота, глубина, x, z } от середины стен (здание с открытым въездом);
--   ramps   — пологие въезды { ширина, x, z низа, y низа, z верха, y верха, stone = } в тех же осях, вместо ступеней;
--   fill    — функция (набор Kit от середины стен, сторона): что стоит внутри здания без комнаты.
-- Возвращает true, если поставила; иначе площадка строит старое здание из деталей.
function HDModels.house(k, race, what, spec, w, d, side, rng)
	if k.root then
		return false
	end
	local template = HDModels.find(race, what)
	if not template then
		return false
	end
	local m, parts = cloneClean(template)
	if #parts == 0 then
		m:Destroy()
		return false
	end
	if m:GetAttribute("Yaw") == nil then
		m:SetAttribute("Yaw", HDModels.CloudYaw)
	end
	for _, p in ipairs(parts) do
		p.Name = "Shell" -- имя меша от генератора не должно случайно сделать его «дверью» или «окном» для HDModels.room
	end
	local e = extents(parts, m)
	local s = spec.height / math.max(e.Y, 0.05)
	local shift = spec.shift or { 0, 0 }
	local house = Instance.new("Model")
	house.Name = "House"
	house.Parent = k.parent
	-- на плиту площадки, а если мостовая двора (рельеф) выше плиты — на мостовую
	local origin = groundAt(k.origin * CFrame.new(shift[1], 0.5, shift[2]), house)
	scaleAndPlace(m, parts, s, origin)
	m.Name = "HD"
	m.Parent = house
	local lo, hi = bounds(parts, origin)
	Solids.add(house, template.Name, origin * CFrame.new((lo.X + hi.X) / 2, lo.Y, (lo.Z + hi.Z) / 2), hi.Y - lo.Y)
	-- середина стен, а не габарита: украшения фасада стоят относительно двери
	HDModels.lookAt(house, race .. "_" .. what, origin * CFrame.new(-shift[1], lo.Y, -shift[2]), hi - lo)
	local room = spec.room
	if room then
		m:SetAttribute("RoomRect", room.rect)
		m:SetAttribute("RoomHeight", room.roomHeight)
		m:SetAttribute("DoorArch", room.door)
		m:SetAttribute("DoorStyle", room.style)
		if room.walls then
			m:SetAttribute("WallColor", room.walls[1])
			m:SetAttribute("WallMaterial", room.walls[2])
		end
		local furnish = room.furnish
		HDModels.room(house, origin, function(fk, W, H, D)
			if furnish then
				furnish(fk, W, H, D, side, rng or Random.new(7))
			end
		end, m, parts, lo, hi)
	elseif spec.solids then
		-- середина стен: центр габарита плюс сдвиг (shift как раз и возвращает стены на середину плиты)
		local hk = Kit.new(house, origin * CFrame.new(-shift[1], 0, -shift[2]), 1, nil)
		for _, b in ipairs(spec.solids) do
			local body = Kit.solid(hk.box(b[1], b[2], b[3], b[4], b[2] / 2, b[5], Kit.C.white, Kit.Mat.Smooth))
			body.Transparency = 1
			body.CastShadow = false
			body.Name = "Body"
		end
		HDModels.ownShell(house)
		for _, r in ipairs(spec.ramps or {}) do
			HDModels.ramp(hk, r[1], r[2], r[3], r[4], r[5], r[6], r.stone)
		end
		if spec.fill then
			spec.fill(hk, side)
		end
	else
		local b = spec.body or { (hi.X - lo.X) * 0.7, (hi.Y - lo.Y) * 0.6, (hi.Z - lo.Z) * 0.7 }
		local hk = Kit.new(house, origin, 1, nil)
		local body = Kit.solid(hk.box(b[1], b[2], b[3], (lo.X + hi.X) / 2, b[2] / 2, (lo.Z + hi.Z) / 2, Kit.C.white, Kit.Mat.Smooth))
		body.Transparency = 1
		body.CastShadow = false
		body.Name = "Body"
	end
	if not spec.solids then
		HDModels.ownShell(house)
	end
	-- флаг команды на углу плиты, слева от входа
	teamFlag(Kit.new(house, k.origin * CFrame.new(0, 0.5, 0), 1, nil), side, -w / 2 + 1, -d / 2 + 1, 0,
		math.max(8, math.min(spec.height * 0.55, 14)), 2.6, 0)
	return true
end

-- Невидимая точка в рамке k: к ней вешают свет HD-фонаря или тыквы
function HDModels.lightPoint(k, x, y, z)
	local p = Kit.noShadow(k.ball(0.2, x, y, z, Color3.new(1, 1, 1), Kit.Mat.Smooth))
	p.Transparency = 1
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	return p
end

HDModels._groupOf = groupOf -- для тестов

return HDModels
