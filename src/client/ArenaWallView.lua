-- ModuleScript "ArenaWallView" -> StarterPlayerScripts.Client
-- Герой у стены арены: камера уходит за стену, и её куски, щиты и зрители закрывали бой (Studio, 0982c83). Подробные
-- сетки камеру не останавливают, а сквозь невидимую стену под ними Roblox её пропускает. Вплотную к герою камеру не
-- придвигаем, босса тогда не видно: прячем у этого игрока ближнюю сторону арены, ту, что повёрнута к камере спиной.
--   View.step(model, camera) — кадр боя, после камеры Roblox; model = nil — боя нет, всё вернуть
-- Зрителей сажает ArenaCrowd, они лежат в workspace.ArenaCrowd.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Map = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ArenaMap"))

local View = {}

local EDGE = Map.FLOOR - 1.5 -- с этого радиуса начинается стена; ближе — песок, герои и существа, их не трогаем
View.FAR = Map.FLOOR + 8 -- дальше камера не отходит: там кончается песок
local MARGIN = math.rad(12) -- кусок стены шире своей середины
local STEP = 0.5 -- на столько стадов сдвинется камера — пересчёт

local pieces, model, crowd = {}, nil, nil -- { part, radius, angle, was }
local seen, crowded, lastX, lastZ = 0, 0, nil, nil

local function add(at, d)
	local p = d:IsA("BasePart") and at:PointToObjectSpace(d.Position)
	local r = p and math.sqrt(p.X * p.X + p.Z * p.Z)
	if r and r > EDGE then
		table.insert(pieces, { part = d, radius = r, angle = math.atan2(p.X, p.Z) })
	end
end

local function hide(e, on)
	if on and e.was == nil then
		e.was = e.part.LocalTransparencyModifier
		e.part.LocalTransparencyModifier = 1
	elseif not on and e.was ~= nil then
		e.part.LocalTransparencyModifier = e.was
		e.was = nil
	end
end

local function clear()
	for _, e in ipairs(pieces) do
		hide(e, false)
	end
	pieces, model, crowd, lastX = {}, nil, nil, nil
end

local function collect(at)
	for _, m in ipairs(model:GetChildren()) do
		if not m:GetAttribute("TrialMonster") and m.Name ~= "Floor" then
			add(at, m)
			for _, d in ipairs(m:GetDescendants()) do
				add(at, d)
			end
		end
	end
	for _, d in ipairs(crowd and crowd:GetChildren() or {}) do
		add(at, d)
	end
end

function View.step(arena, camera)
	local at = arena and camera and arena:GetAttribute("At")
	if not at then
		if model then
			clear()
		end
		return
	end
	local eye = at:PointToObjectSpace(camera.CFrame.Position)
	local r = math.sqrt(eye.X * eye.X + eye.Z * eye.Z)
	if r > View.FAR then -- придвигаем по лучу к герою
		local from = at:PointToObjectSpace(camera.Focus.Position)
		local d = eye - from
		local a, b, c = d.X * d.X + d.Z * d.Z, from.X * d.X + from.Z * d.Z, from.X * from.X + from.Z * from.Z - View.FAR * View.FAR
		if c < 0 and a > 1e-6 then
			eye = from + d * ((-b + math.sqrt(b * b - a * c)) / a)
			r = View.FAR
			camera.CFrame = camera.CFrame.Rotation + at:PointToWorldSpace(eye)
		end
	end
	local people = workspace:FindFirstChild("ArenaCrowd")
	local n, k = #arena:GetChildren(), people and #people:GetChildren() or 0
	if r <= EDGE then
		if model then
			clear()
		end
		return
	end
	if model ~= arena or crowd ~= people or crowded ~= k or n > seen then
		clear()
		model, crowd, seen, crowded = arena, people, n, k
		collect(at)
	end
	if lastX and math.abs(eye.X - lastX) + math.abs(eye.Z - lastZ) < STEP then
		return
	end
	lastX, lastZ = eye.X, eye.Z
	local side = math.atan2(eye.X, eye.Z)
	-- кусок стены под углом a от камеры виден с изнанки, пока r * cos(a) больше радиуса стены
	local wide = math.acos(math.min(1, EDGE / r)) + MARGIN
	for _, e in ipairs(pieces) do
		local a = math.abs((e.angle - side + math.pi) % (2 * math.pi) - math.pi)
		hide(e, a < wide)
	end
end

return View
