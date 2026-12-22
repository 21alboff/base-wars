-- LocalScript "HomeWorkers" -> StarterPlayerScripts.Client
-- Работники зданий своего замка: у моделей со скелетом (Worker_*, их ставит Visuals.Homes.Works) своя поза и занятие.
-- Кузнец бьёт молотом, торговка машет, звонарь звонит; остальные дышат, переминаются и смотрят на подошедшего игрока.
-- Двигаются только ближние к камере и только у этого игрока.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local VIEW = 90 -- дальше от камеры стоят
local NEAR = 14 -- ближе работник поворачивает голову к игроку
local STEP = 1 / 30

local A = CFrame.Angles
local sin, rad = math.sin, math.rad
local function deg(x, y, z)
	return A(rad(x), rad(y), rad(z))
end

local function bump(t, a, b) -- 0, горка от a до b, снова 0
	return t > a and t < b and sin((t - a) / (b - a) * math.pi) or 0
end

-- Позы: таблица { кость = поворот } на момент t. Предметы держатся на предплечьях, поэтому руки подняты всегда.
local POSES = {}
function POSES.Forge(t)
	local k = t % 5.2
	local hit = k < 3.6 and math.max(0, sin(k / 1.2 * 2 * math.pi)) or 0 -- три удара, потом передышка
	return { RightArm = deg(12, 0, 8), RightForeArm = deg(82 - 52 * hit, 0, 0), Spine = deg(-6 * hit, 0, 0) }
end
function POSES.Tavern(t)
	local sip = bump(t % 9, 6, 8)
	return { LeftArm = deg(12 + 18 * sip, 0, -8), LeftForeArm = deg(80 + 25 * sip, 0, 0), RightArm = deg(10, 0, 20), RightForeArm = deg(70, 0, -75) }
end
function POSES.Stable(t)
	return { LeftArm = deg(-8, 0, -22), LeftForeArm = deg(65, 0, 75), Spine = deg(0, 3 * sin(t * 0.5), 0) }
end
function POSES.Market(t)
	local wave = bump(t % 7, 0, 3)
	return { RightArm = deg(35 * wave, 0, 14 * wave), RightForeArm = deg(65 * wave, 0, 22 * wave * sin(t * 9)) }
end
function POSES.Winery(t)
	return { LeftArm = deg(8 + 3 * sin(t * 0.9), 0, -10), Spine = deg(0, 4 * sin(t * 0.6), 0) }
end
function POSES.Chapel(t)
	local ring = bump(t % 8, 0, 4)
	return { RightArm = deg(25, 0, 10), RightForeArm = deg(75, 0, 15 * ring * sin(t * 8)) }
end
function POSES.Mill(t)
	return { LeftArm = deg(60, 0, -20), LeftForeArm = deg(110, 0, 20), RightArm = deg(4 * sin(t * 0.8), 0, 0) }
end
function POSES.Lighthouse(t)
	return { LeftArm = deg(28 + 4 * sin(t * 1.1), 0, 6), LeftForeArm = deg(12, 0, 10 + 4 * sin(t * 1.1 + 0.6)) }
end

local workers = {} -- [заготовка] = { frame, pose, seed, bones = { имя = { bone, rest } }, look }
local function scan()
	local seen = {}
	local bases = player:GetAttribute("InHomeBase") and workspace:FindFirstChild("HomeBases")
	for _, base in ipairs(bases and bases:GetChildren() or {}) do
		for _, holder in ipairs(base:GetChildren()) do
			for _, site in ipairs(holder:GetAttribute("Plot") and holder:GetChildren() or {}) do
				local look = string.match(tostring(site:GetAttribute("HD")), "^Worker_(%a+)")
				if look and POSES[look] then
					local w = workers[site]
					if not w then
						local frame, bones = site:GetAttribute("Frame"), nil
						for _, d in ipairs(site:GetDescendants()) do
							if d:IsA("Bone") then
								bones = bones or {}
								bones[d.Name] = { bone = d, rest = frame:ToObjectSpace(d.WorldCFrame).Rotation }
							end
						end
						-- без костей модель ещё в пути: посмотрим через секунду
						w = bones and { frame = frame, pose = POSES[look], bones = bones, seed = (frame.X * 0.37 + frame.Z * 0.11) % 10, turn = 0 }
					end
					seen[site] = w
				end
			end
		end
	end
	workers = seen
end

local function set(w, name, q)
	local b = w.bones[name]
	if b then
		b.bone.Transform = b.rest:Inverse() * q * b.rest
	end
end

local function animate(w, now, dt)
	local t = now + w.seed
	local pose = w.pose(t)
	-- вес тела с ноги на ногу и дыхание
	local spine = pose.Spine or CFrame.identity
	set(w, "Spine", spine * A(0.015 * sin(t * 1.7), 0, 0.02 * sin(t * 0.45)))
	for name, q in pairs(pose) do
		if name ~= "Spine" then
			set(w, name, q)
		end
	end
	-- голова: к игроку рядом, иначе посматривает по сторонам
	local want = 0.35 * sin(t * 0.37)
	local root = player.Character and player.Character.PrimaryPart
	if root then
		local v = w.frame:PointToObjectSpace(root.Position)
		if v.Z < 1 and v.Magnitude < NEAR then
			want = math.clamp(math.atan2(-v.X, -v.Z), -1, 1)
		end
	end
	w.turn += (want - w.turn) * math.min(1, dt * 5)
	set(w, "Head", A(0, w.turn, 0))
end

local since, slow = 0, 1
RunService.RenderStepped:Connect(function(dt)
	since += dt
	slow += dt
	if since < STEP then
		return
	end
	local step = since
	since = 0
	if slow >= 1 then
		slow = 0
		scan()
	end
	local camera = workspace.CurrentCamera
	local from = camera and camera.CFrame.Position
	if not from then
		return
	end
	local now = os.clock()
	for _, w in pairs(workers) do
		if (w.frame.Position - from).Magnitude < VIEW then
			animate(w, now, step)
		end
	end
end)
