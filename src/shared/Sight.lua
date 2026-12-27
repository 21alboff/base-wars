-- ModuleScript "Sight" -> ReplicatedStorage.Shared (общая для сервера и клиента: посох мага у стрелка и на сервере видит укрытие одинаково)
-- Прямая видимость для ударов героя (отчёт тестера 25): меч, способности и рывок не проходят сквозь стены,
-- закрытые ворота и холмы. Сквозь людей, крипов, солдат и прозрачные для столкновений детали луч проходит.
-- Створки ворот своей стороны пропускаем, только если они и правда открыты: их поднимает клиент, когда герой
-- рядом (GateDoors.client.lua), а в передышку (GatesLocked) они закрыты для всех;
-- поднятые по правилам боя ворота (атрибут Broken) тоже не преграда.
local Players = game:GetService("Players")

local Sight = {}

local LIFT = Vector3.new(0, 1.5, 0) -- луч идёт на высоте груди, а не по земле
local RELIFT = Vector3.new(0, 3, 0) -- если упёрлись в землю, пробуем повыше: кочка не стена
local TRIES = 40 -- сколько деталей без столкновений можно миновать на пути
local GATE_NEAR = 18 -- свои ворота поднимаются в 16 стадах (GateDoors.client.lua), запас 2 на пинг
local CLIENT = game:GetService("RunService"):IsClient()

-- Свои ворота подняты перед героем в точке from
local function gateOpenFor(gate, from, side)
	if CLIENT then
		return false -- у клиента поднятая створка и правда уехала вверх: раз луч в неё попал, она закрыта
	end
	if side == nil or gate:GetAttribute("Side") ~= side or workspace:GetAttribute("GatesLocked") then
		return false
	end
	local closed = gate:GetAttribute("ClosedCFrame")
	local at = closed and closed.Position or gate:GetPivot().Position
	return Vector3.new(from.X - at.X, 0, from.Z - at.Z).Magnitude <= GATE_NEAR
end

-- Деталь, которая не мешает удару
local function passable(part, side, from)
	if not part.CanCollide then
		return true
	end
	local model = part:FindFirstAncestorOfClass("Model")
	while model do
		if model:FindFirstChildOfClass("Humanoid") or model:GetAttribute("Creep") or model:GetAttribute("Soldier") then
			return true
		end
		if model.Name == "Gate" and (model:GetAttribute("Broken") or gateOpenFor(model, from, side)) then
			return true
		end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return false
end

-- Цель стоит внутри ствола дерева: существа ходят сквозь стволы (server/TreeTrunks), и ствол вокруг самой цели
-- её не прячет. Ствол — вертикальный цилиндр, его толщина в Size.Y; фонарь, указатель и святилище — коробки,
-- у них Size.Y высота, а толщина в X и Z: раньше высота шла за толщину, и они не укрывали никого рядом (отчёт dot 349)
local TRUNK_GAP = 0.6
local function trunkAround(part, target)
	if part.CollisionGroup ~= "TreeTrunks" then
		return false
	end
	if part.Shape ~= Enum.PartType.Cylinder then
		local at = part.CFrame:PointToObjectSpace(target)
		return math.abs(at.X) <= part.Size.X / 2 + TRUNK_GAP and math.abs(at.Z) <= part.Size.Z / 2 + TRUNK_GAP
	end
	local dx, dz = target.X - part.Position.X, target.Z - part.Position.Z
	return math.sqrt(dx * dx + dz * dz) <= part.Size.Y / 2 + TRUNK_GAP
end

-- Первая преграда на отрезке a→b: точка попадания или nil, если путь свободен.
-- slack — земля и пол ближе этого к b не в счёт (по умолчанию 1,5: на них стоит сама цель); dry — вода не преграда;
-- target — в b стоит цель удара: ствол дерева, в котором она оказалась, не в счёт;
-- hero — где стоит герой, если луч идёт не от него: свои ворота поднимает он, а не точка взрыва
local function firstWall(a, b, ignore, side, slack, dry, target, hero)
	local dir = b - a
	if dir.Magnitude < 0.5 then
		return nil
	end
	local skip = {}
	for _, inst in ipairs(ignore or {}) do
		if inst then
			table.insert(skip, inst)
		end
	end
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then
			table.insert(skip, p.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = dry == true
	local last = nil
	for _ = 1, TRIES do
		params.FilterDescendantsInstances = skip
		local hit = workspace:Raycast(a, dir, params)
		if not hit then
			return nil
		end
		-- земля или пол под самой целью — не преграда. Стена вплотную к цели — преграда (отчёт dot 126).
		if (hit.Position - b).Magnitude <= (slack or 1.5) and (hit.Instance:IsA("Terrain") or hit.Normal.Y > 0.7) then
			return nil
		end
		last = hit.Position
		if hit.Instance:IsA("Terrain") or not (passable(hit.Instance, side, hero or a) or (target and trunkAround(hit.Instance, b))) then
			return hit.Position
		end
		table.insert(skip, hit.Instance)
	end
	return last -- слишком много деталей на пути: считаем его закрытым, а не свободным
end

-- Видно ли цель: from и to — центры героя и цели. ignore — модели, которые луч не замечает.
-- side — сторона героя в матче (его ворота не преграда).
-- path = true — проверяем путь, а не удар по цели: ствол дерева в конце пути тоже преграда.
-- hero — где стоит герой, если бьёт не он сам, а взрыв или скелет в точке from (отчёт dot 349).
function Sight.clear(from, to, ignore, side, path, hero)
	if not from or not to then
		return true
	end
	local wall = firstWall(from + LIFT, to + LIFT, ignore, side, nil, nil, not path, hero)
	if not wall then
		return true
	end
	-- земля между ними: может быть просто склон, смотрим выше
	return firstWall(from + RELIFT, to + RELIFT, ignore, side, nil, nil, not path, hero) == nil
end

-- Докуда можно рывком пройти от from к to: до первой преграды минус запас. Возвращает точку на линии from→to.
function Sight.reach(from, to, ignore, side, margin)
	local flat = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
	local len = flat.Magnitude
	if len < 0.01 then
		return from
	end
	margin = margin or 2.5
	-- смотрим дальше точки прибытия на запас: firstWall не замечает стену в последних 1,5 стада луча,
	-- и рывок, кончавшийся у самой стены, ставил героя в неё или за неё
	local past = to + flat.Unit * (margin + 1.5)
	local wall = firstWall(from + LIFT, past + LIFT, ignore, side)
	if wall then
		wall = firstWall(from + RELIFT, past + RELIFT, ignore, side) -- склон не останавливает рывок, стена — да
	end
	if not wall then
		return to
	end
	local hitFlat = Vector3.new(wall.X - from.X, 0, wall.Z - from.Z).Magnitude
	return from + flat.Unit * math.clamp(hitFlat - margin, 0, len)
end

-- Высота пола под точкой pos (центр героя или существа) на его же этаже. Луч идёт не с неба, а чуть выше
-- самой точки: иначе первой находилась крыша Цитадели, и Скачок забрасывал героя на неё (проверка в Studio 22.12).
-- Запас вверх нужен на склон (Sight.reach пускает на подъём до 3 стадов); потолок ниже запаса его урезает.
-- Деревья без столкновений, люди и существа полом не считаются. Пола нет — nil.
local HEAD = 4.5
function Sight.floorY(pos, ignore)
	local ceiling = firstWall(pos, pos + Vector3.new(0, HEAD + 1.5, 0), ignore, nil)
	local up = ceiling and math.max(0, ceiling.Y - pos.Y - 0.1) or HEAD
	local top = pos + Vector3.new(0, up, 0)
	local floor = firstWall(top, top - Vector3.new(0, 400, 0), ignore, nil)
	return floor and floor.Y or nil
end

-- Помещается ли герой стоя на полу высотой floor под точкой pos: над полом 5 стадов до потолка
-- и по 1,2 стада в стороны на высоте пояса и головы (луч в обе стороны: из толщи детали её не видно).
-- У ног — решётка из шести линий на высоте 1,3: ловит перила моста (1,8) под любым углом, а ступени нет.
-- Рельеф у ног не в счёт: склон не преграда (замер в отчёте dot 153).
-- Свои ворота тут всегда преграда: сервер считает их открытыми за 22 стада, а на экране они поднимаются с 16,
-- и рывок издалека ставил бы героя в ещё закрытую створку (отчёт dot 130). Пролетать сквозь них можно.
local SIDES = { Vector3.new(1.2, 0, 0), Vector3.new(-1.2, 0, 0), Vector3.new(0, 0, 1.2), Vector3.new(0, 0, -1.2) }
local FEET = 1.3
local GRID = {}
for _, o in ipairs({ -1.2, 0, 1.2 }) do
	table.insert(GRID, { Vector3.new(-1.2, FEET, o), Vector3.new(1.2, FEET, o) })
	table.insert(GRID, { Vector3.new(o, FEET, -1.2), Vector3.new(o, FEET, 1.2) })
end
function Sight.fits(pos, floor, ignore)
	local feet = Vector3.new(pos.X, floor + 0.3, pos.Z)
	if firstWall(feet, feet + Vector3.new(0, 4.7, 0), ignore, nil, 0, true) then
		return false
	end
	local base = Vector3.new(pos.X, floor, pos.Z)
	local noGround = { workspace.Terrain }
	for _, inst in ipairs(ignore or {}) do
		table.insert(noGround, inst)
	end
	for _, line in ipairs(GRID) do
		local a, b = base + line[1], base + line[2]
		if firstWall(a, b, noGround, nil, 0, true) or firstWall(b, a, noGround, nil, 0, true) then
			return false
		end
	end
	for _, h in ipairs({ 2.5, 4.3 }) do
		local at = Vector3.new(pos.X, floor + h, pos.Z)
		for _, off in ipairs(SIDES) do
			if firstWall(at, at + off, ignore, nil, 0, true) or firstWall(at + off, at, ignore, nil, 0, true) then
				return false
			end
		end
	end
	return true
end

-- Куда рывок ставит центр героя: самая дальняя точка пути from→to, где он помещается. Под низким мостом
-- места нет, и герой, поставленный внутрь настила, улетал в небо или под карту (проверка в Studio 22.12).
-- Места нет нигде на пути — nil: героя не трогаем совсем. Даже поворот на месте опасен: пловец под мостом
-- наклонён, и, выпрямленный, он упирался головой в настил и подлетал (проверка в Studio 22.12).
function Sight.landing(from, to, ignore)
	local flat = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
	local len = flat.Magnitude
	local d = len
	while d >= 1 do
		local p = from + flat.Unit * d
		local floor = Sight.floorY(p, ignore) -- пола нет — под точкой пустота, туда нельзя
		if floor and Sight.fits(p, floor, ignore) then
			return Vector3.new(p.X, floor + 3, p.Z)
		end
		d -= 1
	end
	return nil
end

-- Посох бьёт строго по прямой: где заряд пролетает на экране, там и проверяем. Навершие выше груди,
-- поэтому мелкая кочка не мешает, но стена, склон горы и дом останавливают заряд (замечание ilias 22.12:
-- «выстрелы посохом пролетают сквозь стены» — раньше хватало просвета над преградой).
local TIP = Vector3.new(0, 2.5, 0)
local AIMS = { Vector3.new(0, 1, 0), Vector3.new(0, 1.8, 0) } -- грудь цели, потом голова

-- Куда попадёт заряд, пущенный от from в цель to (центры): точка на цели или nil, если путь закрыт
function Sight.shotAt(from, to, ignore, side)
	for _, aim in ipairs(AIMS) do
		if not firstWall(from + TIP, to + aim, ignore, side, nil, nil, true) then
			return to + aim
		end
	end
	return nil
end

-- Докуда долетает заряд без цели: до первой преграды. Один расчёт у клиента и сервера.
function Sight.shotEnd(from, to, ignore, side)
	return firstWall(from + TIP, to + TIP, ignore, side) or (to + TIP)
end

-- Откуда заряд вылетает на экране: из навершия, а если оно просунулось сквозь стену — от самого героя
function Sight.muzzle(from, tip, ignore, side)
	return firstWall(from + TIP, tip, ignore, side) and from + TIP or tip
end

return Sight
