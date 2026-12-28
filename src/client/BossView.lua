-- ModuleScript "BossView" -> StarterPlayerScripts.Client
-- Камера в бою с высоким боссом Арены: стоит дальше, а босс, закрывший героя, полупрозрачен только у этого игрока.
-- Числа и правила — Shared.BossViewRules.
--   View.step(look, models, camera, dt) — каждый кадр после камеры Roblox. look — облик босса идущего боя или nil,
--                                         models — его существа (показ кончился), camera — nil, пока камеру ведёт сценка

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Rules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("BossViewRules"))

local player = Players.LocalPlayer
local View = {}

------------------------------------------------------------------
-- Прозрачность
------------------------------------------------------------------
local AGAIN = 0.5 -- детали, приехавшие позже, подхватываем раз в столько секунд
local bodies = {} -- [модель] = { fade, freeAt, parts, listAt }

-- Деталь, которую спрятали другие (гибель, загрузка, просыпание), не трогаем
local function paint(st, k)
	for _, p in ipairs(st.parts) do
		if (p.LocalTransparencyModifier or 0) < 0.99 then
			p.LocalTransparencyModifier = k
		end
	end
end

local function drop(model, st)
	if st.parts then
		paint(st, 0)
	end
	bodies[model] = nil
end

local function stepBody(model, body, eye, hero, now, dt)
	local root = model.PrimaryPart
	if not root then
		return
	end
	local st = bodies[model]
	local foot = root.Position - Vector3.new(0, model:GetAttribute("RootHeight") or root.Size.Y / 2, 0)
	local blocked = Rules.blocks(eye, hero, foot, body, st and st.fade > 0 and Rules.MARGIN or 0)
	if not st then
		if not blocked then
			return
		end
		st = { fade = 0 }
		bodies[model] = st
	end
	local was = st.fade
	local k = Rules.fade(st, blocked, now, dt)
	if k == 0 then
		drop(model, st)
	elseif k ~= was or now >= st.listAt then
		if now >= (st.listAt or 0) then
			st.listAt, st.parts = now + AGAIN, {}
			for _, d in ipairs(model:GetDescendants()) do
				if d:IsA("BasePart") then
					table.insert(st.parts, d)
				end
			end
		end
		paint(st, k)
	end
end

------------------------------------------------------------------
-- Расстояние
------------------------------------------------------------------
local zoom = {} -- см. Rules.zoom
local least, most = nil, nil -- пределы игрока, пока держим свои

local function stepZoom(back, camera, dt)
	if not camera or not back and not least then
		return
	end
	local lo, hi = Rules.zoom(zoom, back, (camera.CFrame.Position - camera.Focus.Position).Magnitude, dt)
	if lo or hi then
		if not least then
			least, most = player.CameraMinZoomDistance, player.CameraMaxZoomDistance
		end
		player.CameraMinZoomDistance = lo and math.clamp(lo, least, most) or least
		player.CameraMaxZoomDistance = hi and math.clamp(hi, least, most) or most
	elseif least then
		player.CameraMinZoomDistance, player.CameraMaxZoomDistance = least, most
		least, most = nil, nil
	end
end

function View.step(look, models, camera, dt)
	local body = look and Rules.Bodies[look]
	stepZoom(body and body.back, camera, dt)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local seen = {}
	if body and camera and root then
		local now = os.clock()
		for _, m in ipairs(models) do
			local own = Rules.Bodies[m:GetAttribute("Look")]
			if own then
				seen[m] = true
				stepBody(m, own, camera.CFrame.Position, root.Position, now, dt)
			end
		end
	end
	for m, st in pairs(bodies) do
		if not seen[m] then
			drop(m, st)
		end
	end
end

return View
