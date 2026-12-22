-- LocalScript "CreepLife" -> StarterPlayerScripts
-- Оживляет существ в кэмпах (workspace.Creeps, строит Server.Heroes.Creeps): волков, вожака, кабанов, голема, тролля.
-- Только картинка на клиенте: сервер держит существо на суставах (Motor6D) неподвижным, здесь каждый кадр
-- задаётся Transform суставов. На бой, урон и попадания это не влияет.
--   ходьба и бег: лапы и руки шагают по скорости, тело покачивается; стоя — дышит, крутит головой, виляет хвостом;
--   замах (атрибуты Move, WindupAt, WindupLen): волк приседает и прижимает голову, кабан роет землю копытом,
--     голем вскидывает руки над головой или заносит валун, тролль заносит дубину или запрокидывает голову перед рёвом;
--   удар (StrikeAt): бросок с укусом, разбег с опущенной головой, удар кулаками о землю, бросок валуна,
--     размах дубиной по кругу, рёв с раскинутыми руками;
--   ранен (HurtAt): вздрагивает; оглушён (StunUntil): шатается, голова болтается; голем раскрылся (ExposedUntil):
--     стоит согнувшись и тяжело дышит; ярость (Rage): движения быстрее и резче;
--   гибель (DieAt): зверь лопается на кубики своего цвета (HitPunch.pop), великан падает ничком и лопается на земле;
--   удар героя наклоняет и отбрасывает тело (HitPunch.bend).
-- Если на существе надета модель со скелетом (дочерняя модель «HD»), её кости называются как суставы и стоят в тех же
-- точках: они повторяют движение суставов, а тело целиком модель повторяет сама, потому что приварена к Body.
-- Существа Коридора испытаний (Server.Trials.Monsters) двигаются здесь же: сервер помечает их меткой TrialCreep,
-- а высоту пола зала пишет в атрибут FloorY, лучи к земле им не нужны.
-- Движения крупные и не быстрые: на слабом компьютере (6–9 кадров в секунду) мелкое не видно.
--
-- Оси суставов — оси существа: перед -Z, правый бок +X, верх +Y. Поворот вокруг X положительный — вперёд-вверх
-- (рука или лапа уходит вперёд, тело задирает перед), вокруг Y положительный — влево, вокруг Z положительный —
-- правая рука в сторону (левая — отрицательный).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local sin, abs, max, min, clamp, pi = math.sin, math.abs, math.max, math.min, math.clamp, math.pi

-- Нагрузка: кого камера не видит, того не считаем; ближние двигаются каждый кадр, дальние реже.
-- Расстояния берутся из Config.Graphics (CreepView, CreepFull), в «Лёгкой графике» они короче.
local LiteMode = require(script.Parent:WaitForChild("LiteMode"))
local Punch = require(script.Parent:WaitForChild("HitPunch"))
local CreepShow = require(script.Parent:WaitForChild("CreepShow")) -- когти, валуны, камни вокруг удара
local MID_STEP = 1 / 15 -- дальше CreepFull
local FAR_STEP = 1 / 8 -- последняя треть до CreepView
local MARGIN = 12 -- запас по краям экрана: великан и его дубина крупнее точки корня
local STRIKE = 0.55 -- сколько длится удар после StrikeAt
local DEATH_FALL = 0.5
local POP_AT = 0.1 -- зверь лопается сразу после белой вспышки, великан — когда упал

local JOINTS = { "Body", "Head", "Tail", "EarL", "EarR", "LegFL", "LegFR", "LegBL", "LegBR", "ArmL", "ArmR", "LegL", "LegR" }

local function smooth(x)
	x = clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- 0 → 1 быстро, потом плавно обратно к 0 за время len
local function hit(age, len, rise)
	if age < 0 or age >= len then
		return 0
	end
	rise = rise or 0.12
	if age < rise then
		return smooth(age / rise)
	end
	return 1 - smooth((age - rise) / (len - rise))
end

local creeps = {} -- [модель] = состояние

local function track(model)
	if creeps[model] or not model:IsA("Model") then
		return
	end
	local root = model:WaitForChild("HumanoidRootPart", 10)
	local body = model:WaitForChild("Body", 10)
	if not root or not body or not model.Parent then
		return
	end
	local st = {
		model = model,
		root = root,
		body = body,
		joints = {},
		pose = {},
		giant = model:FindFirstChild("ArmR") ~= nil,
		boar = model:FindFirstChild("TuskL") ~= nil and model:FindFirstChild("ArmR") == nil,
		golem = model:FindFirstChild("EyeL") ~= nil,
		phase = math.random() * 2,
		seed = math.random() * 10,
		floorY = model:GetAttribute("FloorY"), -- пол зала Коридора; у существ лагерей нет
		lastPos = root.Position,
		speed = 0,
		look = 0,
	}
	local hum = model:FindFirstChildOfClass("Humanoid")
	st.hip = hum and hum.HipHeight or 1
	st.size = body.Size
	st.scale = st.giant and 1 or body.Size.Y / 1.6 -- волк из деталей при scale 1 высотой 1.6
	for _, name in ipairs(JOINTS) do
		local part = model:FindFirstChild(name)
		local m = part and part:FindFirstChild(name)
		if m and m:IsA("Motor6D") then
			st.joints[name] = m
			st.pose[name] = { 0, 0, 0, 0, 0, 0 } -- сдвиг x, y, z и повороты вокруг x, y, z (сглаженные)
		end
	end
	if not st.joints.Body then
		return -- старая модель на сварках: оживлять нечего
	end
	-- цвета для хлопка: у погибшего сервер красит детали в серый
	local head = model:FindFirstChild("Head")
	st.colors = { body.Color, head and head.Color or body.Color, body.Color:Lerp(Color3.new(1, 1, 1), 0.25) }
	creeps[model] = st
end

-- Кости надетой модели. Она может доехать до клиента позже существа, поэтому ищем её, пока не найдём.
-- Поворот сустава (в осях существа) переводится в оси кости: Transform = R⁻¹ · T · R, R — поворот кости в покое.
local function findBones(st, now)
	if st.bones or now < (st.nextLook or 0) then
		return
	end
	st.nextLook = now + 0.5
	local hd = st.model:FindFirstChild("HD")
	if not hd then
		return
	end
	local bones, n = {}, 0
	for _, d in ipairs(hd:GetDescendants()) do
		if d:IsA("Bone") and d.Name ~= "Body" and st.joints[d.Name] then
			d.Transform = CFrame.identity
			bones[d.Name] = d
			n += 1
		end
	end
	local need = 0
	for name in pairs(st.joints) do
		need += name ~= "Body" and 1 or 0
	end
	if n < need and now < (st.bonesBy or math.huge) then
		st.bonesBy = st.bonesBy or now + 5 -- доехали не все кости: ждём ещё, но не дольше 5 с
		return
	end
	st.bones = {}
	for name, d in pairs(bones) do
		local r = st.body.CFrame:ToObjectSpace(d.WorldCFrame).Rotation
		st.bones[name] = { d, r, r:Inverse() }
	end
end

local function untrack(model)
	creeps[model] = nil
end

-- Набор целей на кадр: t[имя] = { x, y, z, rx, ry, rz }
local target = {}
local function want(name)
	local t = target[name]
	if not t then
		t = { 0, 0, 0, 0, 0, 0 }
		target[name] = t
	end
	return t
end

local function resetTargets()
	for _, t in pairs(target) do
		for i = 1, 6 do
			t[i] = 0
		end
	end
end

local function attr(model, name)
	local v = model:GetAttribute(name)
	return type(v) == "number" and v or nil
end

-- Ближайший герой рядом: зверь поворачивает к нему голову
local function nearestCharacter(pos)
	local best, bestD = nil, 26
	for _, p in ipairs(Players:GetPlayers()) do
		local ch = p.Character
		local r = ch and ch:FindFirstChild("HumanoidRootPart")
		if r then
			local d = (r.Position - pos).Magnitude
			if d < bestD then
				best, bestD = r, d
			end
		end
	end
	return best
end

------------------------------------------------------------------
-- Звери: волк, вожак, кабан
------------------------------------------------------------------
local function poseBeast(st, now, srv, dt)
	local m = st.model
	local s = st.scale
	local rage = m:GetAttribute("Rage") == true
	local B, H, T = want("Body"), want("Head"), want("Tail")
	local FL, FR, BL, BR = want("LegFL"), want("LegFR"), want("LegBL"), want("LegBR")
	local EL, ER = want("EarL"), want("EarR")

	-- Шаг: диагональные пары лап вместе (рысь), на бегу шире и выше
	local run = clamp(st.speed / (10 * s), 0, 1.6)
	local dash = (attr(m, "DashUntil") or 0) > srv
	if dash then
		run = 2.2 -- галоп разбега
	end
	local w = sin(st.phase * 2 * pi)
	local amp = 0.75 * min(run, 1.3)
	FL[4] += w * amp
	BR[4] += w * amp
	FR[4] -= w * amp
	BL[4] -= w * amp
	B[2] += abs(w) * 0.18 * s * min(run, 1.3)
	B[4] += w * 0.05 * min(run, 1)
	H[4] -= w * 0.08 * min(run, 1)
	-- стоя: дышит, хвост виляет, уши подёргиваются
	local idle = 1 - clamp(run, 0, 1)
	B[2] += sin(now * 1.7 + st.seed) * 0.05 * s * idle
	T[5] += sin(now * (rage and 5 or 2.2) + st.seed) * (0.35 + 0.2 * idle)
	T[4] += 0.25 * min(run, 1) -- на бегу хвост выше
	local flick = max(0, sin(now * 0.9 + st.seed * 3) - 0.85) * 4
	EL[6] -= flick * 0.4
	ER[6] += flick * 0.3

	-- Голова к ближайшему герою
	if idle > 0.3 then
		local ch = nearestCharacter(st.root.Position)
		local yaw = 0
		if ch then
			local d = st.root.CFrame:VectorToObjectSpace(ch.Position - st.root.Position)
			yaw = math.atan2(-d.X, -d.Z)
		else
			yaw = sin(now * 0.4 + st.seed) * 0.4
		end
		st.look += (clamp(yaw, -0.7, 0.7) - st.look) * min(1, dt * 3)
		H[5] += st.look * idle
	end

	-- Ярость: голова ниже, тело подрагивает
	if rage then
		H[4] -= 0.2
		B[6] += sin(now * 23) * 0.03
	end

	-- Замах
	local move = m:GetAttribute("Move")
	local wAt, wLen = attr(m, "WindupAt"), attr(m, "WindupLen")
	if wAt and wLen then
		local e = smooth((srv - wAt) / max(0.2, wLen * 0.6))
		if move == "charge" then
			-- кабан: голова к земле, зад приподнят, переднее копыто роет землю, всё тело дрожит
			H[4] -= 0.35 * e
			B[4] -= 0.08 * e
			B[2] += 0.1 * s * e
			B[3] += 0.4 * s * e
			FL[4] += (0.3 + sin(srv * 13) * 0.55) * e
			FR[4] -= 0.15 * e
			BL[4] -= 0.25 * e
			BR[4] -= 0.25 * e
			B[1] += sin(srv * 31) * 0.06 * s * e
		else
			-- волк: приседает на задние лапы, прижимает голову и уши
			B[2] -= 0.3 * s * e
			B[3] += 0.7 * s * e
			B[4] += 0.1 * e
			H[4] -= 0.3 * e
			FL[4] += 0.45 * e
			FR[4] += 0.45 * e
			BL[4] -= 0.5 * e
			BR[4] -= 0.5 * e
			EL[4] -= 0.6 * e
			ER[4] -= 0.6 * e
		end
	end

	-- Удар: волк бросается вперёд и кусает (голова снизу вверх)
	local sAt = attr(m, "StrikeAt")
	if sAt and move ~= "charge" then
		-- прыжок по дуге: взлетает передом вверх, приземляется на лапы, голова бьёт сверху вниз
		local age = srv - sAt
		local k = hit(age, STRIKE, 0.09)
		local leap = sin(clamp(age / 0.24, 0, 1) * pi)
		local side = (st.strikes or 1) % 2 == 0 and 1 or -1 -- лапа, которой рвёт, меняется
		B[3] -= 2 * s * k
		B[2] += 0.75 * s * leap
		B[4] += 0.32 * leap - 0.22 * k
		B[6] += 0.2 * side * k
		B[5] += 0.16 * side * k
		H[4] += 0.55 * leap - 0.15 * k
		FL[4] += (side > 0 and 1.5 or 0.7) * leap + 0.35 * k
		FR[4] += (side > 0 and 0.7 or 1.5) * leap + 0.35 * k
		BL[4] -= 0.8 * k
		BR[4] -= 0.8 * k
		T[4] += 0.5 * k
	end
	if dash then
		H[4] -= 0.5 -- разбег: голова опущена, клыки вперёд
		B[4] -= 0.1
	end

	-- Оглушён: шатается, голова болтается
	if (attr(m, "StunUntil") or 0) > srv then
		B[6] += sin(srv * 4) * 0.14
		H[5] += sin(srv * 3.1) * 0.5
		H[4] -= 0.3
		FL[6] += 0.15
		FR[6] -= 0.15
	end
end

------------------------------------------------------------------
-- Великаны: голем, тролль
------------------------------------------------------------------
local function poseGiant(st, now, srv, dt)
	local m = st.model
	local rage = m:GetAttribute("Rage") == true
	local B, H = want("Body"), want("Head")
	local AL, AR, LL, LR = want("ArmL"), want("ArmR"), want("LegL"), want("LegR")

	-- Тяжёлый шаг: ноги вперёд-назад, руки навстречу, тело переваливается
	local run = clamp(st.speed / 9, 0, 1.4)
	local w = sin(st.phase * 2 * pi)
	local amp = 0.55 * min(run, 1.2)
	LL[4] += w * amp
	LR[4] -= w * amp
	AL[4] -= w * amp * 0.7
	AR[4] += w * amp * 0.7
	B[6] += w * 0.07 * min(run, 1)
	B[2] += (abs(w) - 0.5) * 0.3 * min(run, 1)
	-- стоя: глубоко дышит, руки чуть покачиваются, оглядывается
	local idle = 1 - clamp(run, 0, 1)
	local breath = sin(now * 1.3 + st.seed)
	B[2] += breath * 0.08 * idle
	B[4] += breath * 0.03 * idle
	AL[6] -= (0.08 + breath * 0.04) * idle
	AR[6] += (0.08 + breath * 0.04) * idle
	if idle > 0.3 then
		local ch = nearestCharacter(st.root.Position)
		local yaw = ch and math.atan2(-st.root.CFrame:VectorToObjectSpace(ch.Position - st.root.Position).X,
			-st.root.CFrame:VectorToObjectSpace(ch.Position - st.root.Position).Z) or sin(now * 0.3 + st.seed) * 0.35
		st.look += (clamp(yaw, -0.6, 0.6) - st.look) * min(1, dt * 2)
		H[5] += st.look * idle
	end
	if rage then
		B[4] -= 0.12
		H[4] -= 0.15
		B[1] += sin(now * 19) * 0.05
	end

	local move = m:GetAttribute("Move")
	local wAt, wLen = attr(m, "WindupAt"), attr(m, "WindupLen")
	if wAt and wLen then
		local e = smooth((srv - wAt) / max(0.25, wLen * 0.7))
		if move == "slam" then
			-- голем: обе руки над головой, встаёт во весь рост и откидывается назад
			AL[4] += 2.8 * e
			AR[4] += 2.8 * e
			AL[6] += 0.25 * e
			AR[6] -= 0.25 * e
			B[4] += 0.22 * e
			B[2] += 0.35 * e
			H[4] += 0.25 * e
		elseif move == "throw" then
			-- голем: заносит правую руку с валуном за голову, корпус развёрнут вправо
			AR[4] += 3.3 * e
			AL[4] += 0.6 * e
			B[5] -= 0.45 * e
			B[4] += 0.15 * e
		elseif move == "sweep" then
			-- тролль: дубина отведена в сторону и назад, корпус скручен вправо
			AR[6] += 1.45 * e
			AR[4] -= 0.3 * e
			B[5] -= 0.75 * e
			LL[4] += 0.3 * e
			LR[4] -= 0.2 * e
		elseif move == "roar" then
			-- тролль: запрокидывает голову, разводит руки, набирает воздух
			B[4] += 0.32 * e
			H[4] += 0.55 * e
			AL[6] -= 1.0 * e
			AR[6] += 1.0 * e
			B[2] += 0.25 * e
		else
			-- тролль: дубина над головой
			AR[4] += 2.6 * e
			AL[4] += 0.4 * e
			B[4] += 0.15 * e
		end
	end

	local sAt = attr(m, "StrikeAt")
	if sAt then
		local age = srv - sAt
		if move == "slam" then
			-- кулаки бьют о землю, великан приседает
			local k = hit(age, STRIKE + 0.2, 0.08)
			AL[4] += 0.9 * k
			AR[4] += 0.9 * k
			B[4] -= 0.4 * k
			B[2] -= 0.45 * k
			H[4] -= 0.2 * k
			LL[4] += 0.35 * k
			LR[4] += 0.35 * k
		elseif move == "throw" then
			local k = hit(age, STRIKE, 0.08)
			AR[4] += 1.2 * k
			B[5] += 0.35 * k
			B[4] -= 0.25 * k
			B[3] -= 0.5 * k
		elseif move == "sweep" then
			-- размах по кругу: корпус проворачивается справа налево, дубина идёт следом
			local k = hit(age, STRIKE + 0.3, 0.3)
			local turn = smooth(age / 0.3)
			if age < STRIKE + 0.3 then
				AR[6] += 1.45 * k
				B[5] += (-0.75 + 2.25 * turn) * k
				B[3] -= 0.4 * k
			end
		elseif move == "roar" then
			local k = hit(age, STRIKE + 0.45, 0.1)
			B[4] -= 0.2 * k
			H[4] -= 0.15 * k
			AL[6] -= 1.4 * k
			AR[6] += 1.4 * k
			AL[4] += 0.5 * k
			AR[4] += 0.5 * k
			B[1] += sin(srv * 41) * 0.08 * k
			H[5] += sin(srv * 29) * 0.12 * k
		else
			-- дубина сверху вниз, шаг вперёд
			local k = hit(age, STRIKE, 0.1)
			AR[4] += 0.8 * k
			B[4] -= 0.25 * k
			B[3] -= 0.6 * k
			LL[4] += 0.35 * k
		end
	end

	-- Голем раскрылся после удара: стоит согнувшись, руки висят, тяжело дышит
	if (attr(m, "ExposedUntil") or 0) > srv and not (sAt and srv - sAt < 0.4) then
		B[4] -= 0.35
		B[2] -= 0.3 + sin(srv * 3) * 0.1
		H[4] -= 0.4
		AL[4] += 0.45
		AR[4] += 0.45
		AL[6] += 0.1
		AR[6] -= 0.1
	end

	-- Оглушён или отброшен: шатается
	if (attr(m, "StunUntil") or 0) > srv then
		B[6] += sin(srv * 3.5) * 0.12
		B[4] += 0.12
		H[5] += sin(srv * 2.7) * 0.35
		AL[6] -= 0.35
		AR[6] += 0.35
	end
end

------------------------------------------------------------------
-- Ранение и гибель (поверх всего)
------------------------------------------------------------------
local function poseHurt(st, srv)
	local hAt = attr(st.model, "HurtAt")
	if not hAt then
		return
	end
	local k = hit(srv - hAt, 0.35, 0.06)
	if k <= 0 then
		return
	end
	local B, H = want("Body"), want("Head")
	local s = st.giant and 1 or st.scale
	B[4] += 0.16 * k
	B[3] += 0.35 * s * k
	B[6] += (st.seed % 2 < 1 and 1 or -1) * 0.08 * k
	H[4] += 0.25 * k
end

-- Пора ли лопнуть: после белой вспышки и не раньше, чем долетит заряд посоха
local function popNow(st, srv, now)
	local dAt = attr(st.model, "DieAt")
	if not dAt or not Punch.arrived(st.model, now) then
		return false
	end
	return srv - dAt >= (st.giant and DEATH_FALL or POP_AT)
end

-- true — великан мёртв, поза целиком задана здесь. Зверь до хлопка остаётся в прежней позе.
local function poseDeath(st, srv)
	local dAt = attr(st.model, "DieAt")
	if not dAt or not st.giant then
		return false
	end
	local age = srv - dAt
	local k = smooth(age / DEATH_FALL)
	local B, H = want("Body"), want("Head")
	local size = st.size
	local center = st.hip + size.Y / 2 -- высота центра тела над землёй
	-- падает ничком вперёд
	local drop = center - size.Z / 2
	B[4] -= 1.5 * k
	B[2] -= drop * k
	B[3] -= size.Y * 0.35 * k
	H[4] += 0.3 * k
	want("ArmL")[4] += 2.6 * k
	want("ArmR")[4] += 2.4 * k
	want("ArmL")[6] -= 0.3 * k
	want("ArmR")[6] += 0.4 * k
	return true
end

------------------------------------------------------------------
-- Кадр
------------------------------------------------------------------
-- Посадка на землю. Humanoid держит корень на одной высоте, а земля под существом с наклоном, и в замахе тело ещё
-- приседает: ноги уходили под землю, сильнее всего у голема. Поэтому лучами узнаём высоту земли под каждой ногой,
-- ставим тело на неё, зверя наклоняем по склону, а ногу, которая всё равно ниже земли, поднимаем (верх уходит в тело).
local RAY_EVERY = 0.1
local RAY_FAR = 0.25 -- дальше CreepFull лучей меньше: один на ногу и реже
local RAY_RETRY = 0.5 -- землю не нашли: ищем снова, даже если существо стоит
local MAX_BURIED = 14 -- корень глубже этого не вытаскиваем: сервер сам вернёт существо домой
local AIRBORNE = 2.5 -- корень выше этого над землёй — существо подбросило, к земле не тянем
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.IgnoreWater = true
local function groundParts()
	local list = { workspace.Terrain }
	local world = workspace:FindFirstChild("World")
	local roads = world and world:FindFirstChild("Roads")
	if roads then
		table.insert(list, roads) -- мосты и съезды; перила и фонари лежат отдельно, в RoadsDecor
	end
	return list
end
local paramsAt = -math.huge

-- Точки подошв в осях корня: носок и пятка каждой ноги, у великана ещё и оба края широкой ступни
local function buildSoles(st)
	st.soles = {}
	local floor = -(st.hip + st.size.Y / 2)
	local s = st.scale
	for name, m in pairs(st.joints) do
		if string.sub(name, 1, 3) == "Leg" then
			local c = m.C0.Position
			local toe, heel = st.giant and 1.5 or 0.45 * s, st.giant and 1.1 or 0.2 * s
			local points = {}
			for _, x in ipairs(st.giant and { -0.8, 0.8 } or { 0 }) do
				for _, z in ipairs({ -toe, heel }) do
					-- g — земля под точкой относительно подошвы в покое: плюс — земля выше
					table.insert(points, { at = Vector3.new(c.X + x, floor, c.Z + z), g = 0 })
				end
			end
			table.insert(st.soles, { name = name, pivot = c, points = points })
		end
	end
end

local function groundUnder(rootY, w)
	-- сначала с высоты корня (под мостом настил над головой — не земля), и только если земли ниже нет — сверху
	local from = Vector3.new(w.X, rootY + 1, w.Z)
	local hit = workspace:Raycast(from, Vector3.new(0, -MAX_BURIED, 0), rayParams)
		or workspace:Raycast(from + Vector3.new(0, MAX_BURIED, 0), Vector3.new(0, -MAX_BURIED, 0), rayParams)
	return hit and hit.Position.Y - w.Y
end

local function readGround(st, now, far)
	local cf = st.root.CFrame
	if st.floorY then
		st.grounded = true
		for _, sole in ipairs(st.soles) do
			for _, point in ipairs(sole.points) do
				point.g = st.floorY - (cf * point.at).Y
			end
		end
		return
	end
	if now < (st.rayAt or 0) or (st.rayCf and (far or not st.rayFar) and (cf.Position - st.rayCf.Position).Magnitude < 0.05
		and cf.LookVector:Dot(st.rayCf.LookVector) > 0.999) then
		return
	end
	st.rayAt = now + (far and RAY_FAR or RAY_EVERY)
	st.rayCf, st.rayFar = cf, far
	if now - paramsAt > 5 then
		paramsAt = now
		rayParams.FilterDescendantsInstances = groundParts()
	end
	st.grounded = true
	for _, sole in ipairs(st.soles) do
		local one = far and groundUnder(cf.Position.Y, cf * Vector3.new(sole.pivot.X, sole.points[1].at.Y, sole.pivot.Z))
		for _, point in ipairs(sole.points) do
			local g
			if far then
				g = one
			else
				g = groundUnder(cf.Position.Y, cf * point.at)
			end
			if g then
				point.g = g
			else
				st.grounded = false -- земли не нашли (обрыв, рельеф ещё не подъехал): стоим как поставил сервер
			end
		end
	end
	if not st.grounded then
		st.rayAt, st.rayCf = now + RAY_RETRY, nil
	end
end

-- Подъём тела и наклон по склону (без учёта позы), сглаженные
local function groundBase(st, dt)
	local lift, pitch, roll = 0, 0, 0
	if st.grounded and #st.soles > 0 then
		local lo, hi, sum = math.huge, -math.huge, 0
		local front, back, left, right, spanZ, spanX = 0, 0, 0, 0, 0, 0
		for _, sole in ipairs(st.soles) do
			local g = 0
			for _, point in ipairs(sole.points) do
				g += point.g / #sole.points
			end
			lo, hi, sum = min(lo, g), max(hi, g), sum + g
			if sole.pivot.Z < 0 then front += g else back += g end
			if sole.pivot.X < 0 then left += g else right += g end
			spanZ, spanX = max(spanZ, abs(sole.pivot.Z) * 2), max(spanX, abs(sole.pivot.X) * 2)
		end
		if st.giant then
			lift = lo + (hi - lo) * 0.3 -- великан стоит прямо, верхняя по склону нога согнута
		else
			lift = sum / #st.soles
			pitch = clamp(math.atan2((front - back) / 2, spanZ), -0.6, 0.6)
			roll = clamp(math.atan2((right - left) / 2, spanX), -0.35, 0.35)
		end
		if lift < -AIRBORNE then
			lift, pitch, roll = 0, 0, 0
		end
	end
	local k = st.lift and min(1, dt * 12) or 1
	st.lift = (st.lift or 0) + (lift - (st.lift or 0)) * k
	st.pitch = (st.pitch or 0) + (pitch - (st.pitch or 0)) * k
	st.roll = (st.roll or 0) + (roll - (st.roll or 0)) * k
end

local function setJoint(st, name, move)
	st.joints[name].Transform = move
	local b = st.bones and st.bones[name]
	if b then
		b[1].Transform = b[3] * move * b[2]
	end
end

local function apply(st, now, dt, dead, far)
	-- Сглаживание: резкие смены (отмена замаха тычком) не дёргают, удары всё равно видны
	-- в самом ударе догоняем позу быстрее: он должен хлестнуть, а не проплыть
	local sAt = attr(st.model, "StrikeAt")
	local since = sAt and workspace:GetServerTimeNow() - sAt or 1
	local a = dead and 1 or min(1, dt * (since < 0.2 and 34 or 16))
	for name in pairs(st.joints) do
		local p = st.pose[name]
		local t = target[name]
		if t then
			for i = 1, 6 do
				p[i] += (t[i] - p[i]) * a
			end
		end
	end
	if not st.soles then
		buildSoles(st)
	end
	readGround(st, now, far)
	groundBase(st, dt)

	local b = st.pose.Body
	local body = CFrame.new(b[1], b[2] + st.lift, b[3])
	if not dead then
		body *= CFrame.Angles(st.pitch, 0, st.roll)
	end
	body *= CFrame.Angles(b[4], b[5], b[6])
	local bend = Punch.bend(st.model, st.root.CFrame, st.hip + st.size.Y / 2, now)
	if bend then
		body = bend * body
	end
	for name in pairs(st.joints) do
		if name ~= "Body" and string.sub(name, 1, 3) ~= "Leg" then
			local p = st.pose[name]
			setJoint(st, name, CFrame.new(p[1], p[2], p[3]) * CFrame.Angles(p[4], p[5], p[6]))
		end
	end
	for _, sole in ipairs(st.soles) do
		local p = st.pose[sole.name]
		local lean = 0
		if not dead then
			-- тело наклонилось — нога в бедре отклоняется обратно и остаётся под телом
			lean = st.giant and -b[4] or -st.pitch * 0.6
		end
		local turn = CFrame.Angles(p[4] + lean, p[5], p[6])
		local move = CFrame.new(p[1], p[2], p[3]) * turn
		if st.grounded and not dead then
			local buried = 0
			for _, point in ipairs(sole.points) do
				local at = body * (sole.pivot + move * (point.at - sole.pivot))
				buried = max(buried, point.at.Y + point.g - at.Y)
			end
			if buried > 0 then
				local up = body:VectorToObjectSpace(Vector3.new(0, min(buried, st.giant and 2.4 or 0.9 * st.scale), 0))
				move = CFrame.new(up) * move
			end
		end
		setJoint(st, sole.name, move)
	end
	setJoint(st, "Body", body)
end

-- Новый замах или удар: зовём постановку (CreepShow) один раз на каждый
local SHOW_FAR = 90
local function showAttack(st, srv, near)
	local m = st.model
	local wAt, sAt = attr(m, "WindupAt"), attr(m, "StrikeAt")
	local newWindup, newStrike = wAt and wAt ~= st.seenWindup, sAt and sAt ~= st.seenStrike
	st.seenWindup, st.seenStrike = wAt or st.seenWindup, sAt or st.seenStrike
	if not near or not (newWindup or newStrike) then
		return
	end
	local kind = st.golem and "golem" or st.giant and "troll" or st.boar and "boar" or "wolf"
	local c = { kind = kind, s = st.scale, floor = st.floorY, move = m:GetAttribute("Move"), cf = function()
		return st.root.CFrame
	end }
	if newWindup and srv - wAt < 0.3 then
		c.len = attr(m, "WindupLen") or 1
		c.alive = function() -- сбитый замах гасит камни
			return m.Parent ~= nil and (m:GetAttribute("WindupAt") == wAt or (attr(m, "StrikeAt") or 0) > wAt)
		end
		CreepShow.windup(c)
	end
	if newStrike and srv - sAt < 0.3 then
		st.strikes = (st.strikes or 0) + 1
		c.n = st.strikes
		CreepShow.strike(c)
	end
end

-- Сколько секунд ждать между обновлениями существа; nil — сейчас его не видно
local function interval(pos, camCf, tanX, tanY, view, full)
	local p = camCf:PointToObjectSpace(pos)
	local dist = p.Magnitude
	if dist > view then
		return nil
	end
	local depth = max(0, -p.Z)
	if p.Z > MARGIN or abs(p.X) > depth * tanX + MARGIN * 1.5 or abs(p.Y) > depth * tanY + MARGIN * 1.5 then
		return nil
	end
	if dist <= full then
		return 0
	end
	return dist > full + (view - full) * 0.67 and FAR_STEP or MID_STEP
end

local function step()
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local camCf = cam.CFrame
	local screen = cam.ViewportSize
	local tanY = math.tan(math.rad(cam.FieldOfView) / 2)
	local tanX = tanY * screen.X / max(1, screen.Y)
	local view, full = LiteMode.get("CreepView", 160), LiteMode.get("CreepFull", 60)
	local now = os.clock()
	local srv = workspace:GetServerTimeNow()
	for model, st in pairs(creeps) do
		if not model.Parent or not st.root.Parent then
			creeps[model] = nil
			continue
		end
		if st.popped then
			continue -- лопнул: модель спрятана, сервер скоро её уберёт
		end
		if popNow(st, srv, now) then
			st.popped = true
			if (camCf.Position - st.root.Position).Magnitude <= view then
				local size = st.size
				local at = st.giant and st.body.Position or st.root.Position
				Punch.pop(model, at, max(size.X, size.Y, size.Z) / 2, st.colors)
			else
				Punch.hide(model)
			end
			continue
		end
		local wait = interval(st.root.Position, camCf, tanX, tanY, view, full)
		showAttack(st, srv, wait ~= nil and (camCf.Position - st.root.Position).Magnitude < SHOW_FAR)
		local real = now - (st.lastAt or now - 1 / 60) -- сколько прошло с прошлого обновления этого существа
		if wait and real >= wait then
			st.lastAt = now
			local dt = min(real, 0.25)
			-- скорость по сдвигу корня (у чужой физики так надёжнее, чем по Velocity)
			local pos = st.root.Position
			local d = pos - st.lastPos
			st.lastPos = pos
			local v = Vector3.new(d.X, 0, d.Z).Magnitude / max(real, 1 / 120)
			if v > 60 then
				v = 0 -- телепорт домой
			end
			st.speed += (v - st.speed) * min(1, dt * 6)
			local stride = st.giant and 5 or 3.2 * st.scale
			local rate = st.speed / stride
			if model:GetAttribute("Rage") == true then
				rate *= 1.25
			end
			if (attr(model, "DashUntil") or 0) > srv then
				rate = 3.2
			end
			st.phase = (st.phase + dt * rate) % 2

			findBones(st, now)
			resetTargets()
			local dead = poseDeath(st, srv)
			if not dead then
				if st.giant then
					poseGiant(st, now, srv, dt)
				else
					poseBeast(st, now, srv, dt)
				end
				poseHurt(st, srv)
			end
			apply(st, now, dt, dead, wait > 0)
		end
	end
end

-- Коридор испытаний: существа лежат внутри коридоров игроков, поэтому находим их по метке (TrialBosses.TAG)
CollectionService:GetInstanceAddedSignal("TrialCreep"):Connect(track)
CollectionService:GetInstanceRemovedSignal("TrialCreep"):Connect(untrack)
for _, m in ipairs(CollectionService:GetTagged("TrialCreep")) do
	task.spawn(track, m)
end

local folder = workspace:WaitForChild("Creeps", 120)
if not folder then
	return
end
-- папку кэмпов сервер пересоздаёт редко, но на всякий случай следим и за заменой
local function watch(f)
	for _, m in ipairs(f:GetChildren()) do
		task.spawn(track, m)
	end
	f.ChildAdded:Connect(function(m)
		task.spawn(track, m)
	end)
	f.ChildRemoved:Connect(untrack)
end
watch(folder)
workspace.ChildAdded:Connect(function(c)
	if c.Name == "Creeps" and c:IsA("Folder") and c ~= folder then
		folder = c
		watch(c)
	end
end)

RunService.PreSimulation:Connect(step)
