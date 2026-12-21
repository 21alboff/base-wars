-- ModuleScript "Sight" -> ReplicatedStorage.Shared (общая для сервера и клиента: посох мага у стрелка и на сервере видит укрытие одинаково)
-- Прямая видимость для ударов героя (отчёт тестера 25): меч, способности и рывок не проходят сквозь стены,
-- закрытые ворота и холмы. Сквозь людей, крипов, солдат и прозрачные для столкновений детали луч проходит.
-- Створки ворот своей стороны пропускаем: их открывает клиент, когда герой рядом (GateDoors.client.lua),
-- поднятые по правилам боя ворота (атрибут Broken) тоже не преграда.
local Players = game:GetService("Players")

local Sight = {}

local LIFT = Vector3.new(0, 1.5, 0) -- луч идёт на высоте груди, а не по земле
local RELIFT = Vector3.new(0, 3, 0) -- если упёрлись в землю, пробуем повыше: кочка не стена
local TRIES = 10

-- Деталь, которая не мешает удару
local function passable(part, side)
	if not part.CanCollide then
		return true
	end
	local model = part:FindFirstAncestorOfClass("Model")
	while model do
		if model:FindFirstChildOfClass("Humanoid") or model:GetAttribute("Creep") or model:GetAttribute("Soldier") then
			return true
		end
		if model.Name == "Gate" and (model:GetAttribute("Broken") or (side ~= nil and model:GetAttribute("Side") == side)) then
			return true
		end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return false
end

-- Первая преграда на отрезке a→b: точка попадания или nil, если путь свободен
local function firstWall(a, b, ignore, side)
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
	for _ = 1, TRIES do
		params.FilterDescendantsInstances = skip
		local hit = workspace:Raycast(a, dir, params)
		if not hit then
			return nil
		end
		if (hit.Position - b).Magnitude <= 1.5 then
			return nil -- упёрлись в саму цель или в землю под ней
		end
		if hit.Instance:IsA("Terrain") or not passable(hit.Instance, side) then
			return hit.Position
		end
		table.insert(skip, hit.Instance)
	end
	return nil
end

-- Видно ли цель: from и to — центры героя и цели. ignore — модели, которые луч не замечает.
-- side — сторона героя в матче (его ворота не преграда).
function Sight.clear(from, to, ignore, side)
	if not from or not to then
		return true
	end
	local wall = firstWall(from + LIFT, to + LIFT, ignore, side)
	if not wall then
		return true
	end
	-- земля между ними: может быть просто склон, смотрим выше
	return firstWall(from + RELIFT, to + RELIFT, ignore, side) == nil
end

-- Докуда можно рывком пройти от from к to: до первой преграды минус запас. Возвращает точку на линии from→to.
function Sight.reach(from, to, ignore, side, margin)
	local wall = firstWall(from + LIFT, to + LIFT, ignore, side)
	if wall then
		wall = firstWall(from + RELIFT, to + RELIFT, ignore, side) -- склон не останавливает рывок, стена — да
	end
	if not wall then
		return to
	end
	local flat = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
	local len = flat.Magnitude
	if len < 0.01 then
		return from
	end
	local hitFlat = Vector3.new(wall.X - from.X, 0, wall.Z - from.Z).Magnitude
	local d = math.max(0, hitFlat - (margin or 2.5))
	return from + flat.Unit * d
end

-- Докуда долетает заряд посоха от from к to (центры): до первой преграды тем же лучом, что Sight.clear
-- (на высоте груди, кочка не стена). Возвращает точку на высоте груди. Один расчёт у клиента и сервера.
function Sight.shotEnd(from, to, ignore, side)
	local wall = firstWall(from + LIFT, to + LIFT, ignore, side)
	if wall and firstWall(from + RELIFT, to + RELIFT, ignore, side) == nil then
		return to + RELIFT -- низкая преграда или склон: заряд идёт поверху, там и рисуем (отчёт dot 99)
	end
	return wall or (to + LIFT)
end

return Sight
