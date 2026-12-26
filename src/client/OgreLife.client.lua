-- LocalScript "OgreLife" -> StarterPlayerScripts
-- Оживляет огров-охранников у кассы гоблина на площади лобби (модели LobbyCastle.BankGuard, строит Visuals/LobbyCastle,
-- HD-модель «Ogre» со скелетом ставит LobbyServer). Только картинка на клиенте, двигаются кости.
--   на посту: дышат, переминаются, моргают, поглядывают по сторонам, время от времени меняют позу рук;
--   игрок подошёл: провожают взглядом, первый кивает и складывает руки на груди, второй хрустит кулаками.
-- Углы поз подобраны в Blender вместе с моделями. Повороты в осях огра: перед -Z, его правая рука +X.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local sin, rad, max, clamp = math.sin, math.rad, math.max, math.clamp

local NEAR = 20 -- игрок ближе — огр следит за ним
local VIEW = 130 -- дальше от камеры не анимируем
local CHANGE = 0.8 -- секунд на смену позы

-- Поза: плечо X Y Z, предплечье X Y Z, градусы для правой руки. У левой Y и Z с обратным знаком.
-- Опущенных рук нет нарочно: так огр шире своего места между кассой и порталом
local POSES = {
	belly = { right = { 62, 44, 1, 10, 0, -41 } },
	fold = { right = { 102, 11, -19, -21, 14, -59 }, left = { 95, 13, -21, -19, 15, -45 } },
	fists = { right = { 82, 18, -8, -15, -2, -53 } },
	back = { right = { -41, 0, -2, -8, 17, -51 } },
}
-- У моделей из Tripo своё сложение, поэтому и углы свои
local BY_MODEL = {
	Folk_Guard = {
		belly = { right = { 39, 16, -8, 13, 5, -44 }, left = { 40, 11, -10, 15, 4, -32 } },
		fold = { right = { 51, 5, -17, 21, 4, -52 }, left = { 44, 4, -17, -6, -8, -42 } },
		fists = { right = { 35, -4, -9, 21, -12, -52 }, left = { 39, 11, -4, 28, -13, -48 } },
		back = { right = { -43, -2, -12, 2, 3, -26 }, left = { -55, -12, -14, 4, -1, -28 } },
	},
	Folk_Guard_2 = {
		belly = { right = { 38, -4, -11, 5, 11, -36 }, left = { 46, 19, -12, 10, 6, -29 } },
		fold = { right = { 82, 31, -18, 9, 2, -47 }, left = { 55, 19, -19, -10, -30, -36 } },
		fists = { right = { 62, 26, -6, 12, -1, -43 }, left = { 55, 22, -4, 16, -3, -43 } },
		back = { right = { -38, 13, -6, -4, 0, -36 }, left = { -41, 43, -6, 13, 9, -31 } },
	},
}
-- кто как стоит: по очереди в покое и когда рядом игрок
local HABITS = {
	Folk_Guard = { idle = { "fold", "back", "fold", "belly" }, near = "fold", nods = true },
	Folk_Guard_2 = { idle = { "belly", "fists", "belly", "back" }, near = "fists" },
	Ogre_Guard = { idle = { "fold", "back", "fold", "belly" }, near = "fold", nods = true },
	Ogre_Guard_2 = { idle = { "belly", "fists", "belly", "back" }, near = "fists" },
}
local SHIFT = 13 -- секунд в одной позе

local function smooth(x)
	x = clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function bump(t, a, b)
	if t <= a or t >= b then
		return 0
	end
	return sin((t - a) / (b - a) * math.pi)
end

local function track(model)
	local ogre = model:FindFirstChild("Ogre")
	local frame = model:GetAttribute("Frame")
	if not (ogre and frame and ogre:FindFirstChildWhichIsA("Bone", true)) then
		return nil -- модель ещё не пришла
	end
	local name = model:GetAttribute("HDName") or ""
	local st = { frame = frame, bones = {}, habit = HABITS[name] or HABITS.Ogre_Guard, poses = BY_MODEL[name] or POSES,
		seed = name:sub(-2) == "_2" and 6.7 or 0, yaw = 0 }
	for _, d in ipairs(ogre:GetDescendants()) do
		if d:IsA("Bone") then
			st.bones[d.Name] = { bone = d, rest = frame:ToObjectSpace(d.WorldCFrame).Rotation }
		end
	end
	local head = ogre:FindFirstChild("Head", true)
	st.eyes = head and head:IsA("Bone") and head.WorldCFrame.Position or (frame * CFrame.new(0, 10, 0)).Position
	return st
end

-- поворот кости в осях огра (как в GoblinLife): Transform = R⁻¹ · Q · R
local function turn(st, name, x, y, z)
	local b = st.bones[name]
	if b then
		b.bone.Transform = b.rest:Inverse() * CFrame.Angles(rad(x), rad(y), rad(z)) * b.rest
	end
end

local function nearestHero(st)
	local best, bestD = nil, NEAR
	for _, plr in ipairs(Players:GetPlayers()) do
		local root = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
		if root then
			local d = root.Position - st.frame.Position
			if math.abs(d.Y) < 12 and Vector3.new(d.X, 0, d.Z).Magnitude < bestD then
				best, bestD = root, Vector3.new(d.X, 0, d.Z).Magnitude
			end
		end
	end
	return best
end

local function setPose(st, name, now)
	if st.pose ~= name then
		st.from = st.arms -- меняем позу с того места, где руки сейчас
		st.pose, st.since = name, now
	end
	local pose = st.poses[name]
	local k = st.from and smooth((now - st.since) / CHANGE) or 1
	local arms = {}
	for i = 1, 12 do
		local to = i <= 6 and pose.right[i] or (pose.left or pose.right)[i - 6]
		arms[i] = st.from and st.from[i] + (to - st.from[i]) * k or to
	end
	st.arms = arms
end

local function animate(st, now, dt)
	local t = now + st.seed
	local hero = nearestHero(st)
	if hero and not st.hero then
		st.metAt = now
	end
	st.hero = hero

	local habit = st.habit
	setPose(st, hero and habit.near or habit.idle[math.floor(t / SHIFT) % #habit.idle + 1], now)

	-- взгляд: за игроком или по сторонам, с остановками
	local yaw, pitch = 0, 0
	if hero then
		local dir = st.frame:VectorToObjectSpace(hero.Position + Vector3.new(0, 1.5, 0) - st.eyes)
		yaw = clamp(math.deg(math.atan2(-dir.X, -dir.Z)), -55, 55)
		pitch = clamp(math.deg(math.atan2(dir.Y, Vector3.new(dir.X, 0, dir.Z).Magnitude)), -25, 5)
	else
		local slot = math.floor(t / 3.4)
		yaw = (((slot * 7919) % 5) - 2) * 15
	end
	local follow = 1 - math.exp(-5 * dt)
	st.yaw += (yaw - st.yaw) * follow
	st.pitch = (st.pitch or 0) + (pitch - (st.pitch or 0)) * follow

	-- кивок знакомому и хруст кулаками
	local met = st.metAt and now - st.metAt or 99
	local nod = habit.nods and 14 * bump(met, 0.5, 1) or 0
	local still = now - st.since -- сколько уже стоит в этой позе
	local crack = st.pose == "fists" and max(bump(still % 5, 1.2, 1.35), bump(still % 5, 1.9, 2.05)) or 0
	local lean = st.pose == "fists" and max(bump(still % 5, 1, 1.7), bump(still % 5, 1.7, 2.4)) or 0

	-- дыхание и перенос веса
	local breath, sway = sin(t * math.pi * 2 / 3), sin(t * math.pi * 2 / 6)
	turn(st, "Spine", 1.2 * breath, 3 * sway, 2.2 * sway)
	turn(st, "Head", st.pitch - nod + breath, st.yaw - 3 * sway, -7 * lean - 1.5 * sway)
	local a, q = st.arms, 5 * crack
	turn(st, "RightArm", a[1] + 1.2 * breath, a[2], a[3])
	turn(st, "RightForeArm", a[4], a[5], a[6] - q)
	turn(st, "LeftArm", a[7] + 1.2 * breath, -a[8], -a[9])
	turn(st, "LeftForeArm", a[10], -a[11], -a[12] + q)

	-- лицо
	local shut = max(bump(t % 4.3, 0, 0.26), bump((t + 1.7) % 9.1, 0, 0.26))
	turn(st, "RightLid", -74 * shut, 0, 0)
	turn(st, "LeftLid", -74 * shut, 0, 0)
	turn(st, "Jaw", -1 - 8 * bump(met, 0.6, 1.8) - 6 * lean, 0, 0)
	local ear = 10 * max(bump(t % 5.3, 0, 0.4), bump(met, 0, 0.6))
	turn(st, "RightEar", 0, 0, ear)
	turn(st, "LeftEar", 0, 0, -ear)
end

local guards = {} -- [модель] = состояние
RunService.RenderStepped:Connect(function(dt)
	local castle = workspace:FindFirstChild("LobbyCastle")
	local cam = workspace.CurrentCamera
	if not (castle and cam) then
		return
	end
	local eye, now = cam.CFrame.Position, os.clock()
	for _, m in ipairs(castle:GetChildren()) do
		if m.Name == "BankGuard" then
			guards[m] = guards[m] or track(m)
			local st = guards[m]
			if st and (st.frame.Position - eye).Magnitude < VIEW then
				animate(st, now, dt)
			end
		end
	end
	for m in pairs(guards) do
		if not m.Parent then
			guards[m] = nil
		end
	end
end)
