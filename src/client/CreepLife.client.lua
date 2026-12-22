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
--   гибель (DieAt): зверь валится набок, великан падает ничком, потом тело уходит в землю.
-- Если на существе надета модель со скелетом (дочерняя модель «HD»), её кости называются как суставы и стоят в тех же
-- точках: они повторяют движение суставов, а тело целиком модель повторяет сама, потому что приварена к Body.
-- Движения крупные и не быстрые: на слабом компьютере (6–9 кадров в секунду) мелкое не видно.
--
-- Оси суставов — оси существа: перед -Z, правый бок +X, верх +Y. Поворот вокруг X положительный — вперёд-вверх
-- (рука или лапа уходит вперёд, тело задирает перед), вокруг Y положительный — влево, вокруг Z положительный —
-- правая рука в сторону (левая — отрицательный).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local sin, abs, max, min, clamp, pi = math.sin, math.abs, math.max, math.min, math.clamp, math.pi

-- Нагрузка: кого камера не видит, того не считаем; ближние двигаются каждый кадр, дальние реже.
-- Расстояния берутся из Config.Graphics (CreepView, CreepFull), в «Лёгкой графике» они короче.
local LiteMode = require(script.Parent:WaitForChild("LiteMode"))
local MID_STEP = 1 / 15 -- дальше CreepFull
local FAR_STEP = 1 / 8 -- последняя треть до CreepView
local MARGIN = 12 -- запас по краям экрана: великан и его дубина крупнее точки корня
local STRIKE = 0.55 -- сколько длится удар после StrikeAt
local DEATH_FALL = 0.5
local DEATH_SINK_AT = 0.75 -- после падения тело уходит в землю (сервер убирает модель через 1.5 с)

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
			B[2] -= 0.25 * s * e
			B[3] += 0.45 * s * e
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
		local k = hit(srv - sAt, STRIKE, 0.1)
		B[3] -= 1.3 * s * k
		B[2] += 0.25 * s * k
		B[4] -= 0.12 * k
		H[4] += 0.45 * k
		FL[4] += 0.9 * k
		FR[4] += 0.75 * k
		BL[4] -= 0.6 * k
		BR[4] -= 0.6 * k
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

-- true — существо мёртво, позы целиком заданы здесь
local function poseDeath(st, srv)
	local dAt = attr(st.model, "DieAt")
	if not dAt then
		return false
	end
	local age = srv - dAt
	local k = smooth(age / DEATH_FALL)
	local bounce = age > DEATH_FALL and age < DEATH_FALL + 0.25 and sin((age - DEATH_FALL) / 0.25 * pi) * 0.12 or 0
	local sink = max(0, age - DEATH_SINK_AT) * 2.2
	local B, H = want("Body"), want("Head")
	local size = st.size
	local center = st.hip + size.Y / 2 -- высота центра тела над землёй
	if st.giant then
		-- падает ничком вперёд
		local drop = center - size.Z / 2
		B[4] -= 1.5 * k
		B[2] -= drop * k + sink - bounce
		B[3] -= size.Y * 0.35 * k
		H[4] += 0.3 * k
		want("ArmL")[4] += 2.6 * k
		want("ArmR")[4] += 2.4 * k
		want("ArmL")[6] -= 0.3 * k
		want("ArmR")[6] += 0.4 * k
	else
		-- заваливается набок, лапы вытянуты
		local side = st.seed % 2 < 1 and 1 or -1
		local drop = center - size.X / 2
		B[6] += side * 1.5 * k
		B[2] -= drop * k + sink - bounce
		H[4] -= 0.25 * k
		H[6] += side * 0.2 * k
		want("Tail")[4] -= 0.3 * k
		for _, n in ipairs({ "LegFL", "LegFR" }) do
			want(n)[4] += 0.45 * k
		end
		for _, n in ipairs({ "LegBL", "LegBR" }) do
			want(n)[4] -= 0.4 * k
		end
	end
	return true
end

------------------------------------------------------------------
-- Кадр
------------------------------------------------------------------
local function apply(st, dt, dead)
	-- Сглаживание: резкие смены (отмена замаха тычком) не дёргают, удары всё равно видны
	local a = dead and 1 or min(1, dt * 16)
	for name, m in pairs(st.joints) do
		local p = st.pose[name]
		local t = target[name]
		if t then
			for i = 1, 6 do
				p[i] += (t[i] - p[i]) * a
			end
		end
		local move = CFrame.new(p[1], p[2], p[3]) * CFrame.Angles(p[4], p[5], p[6])
		m.Transform = move
		local b = st.bones and st.bones[name]
		if b then
			b[1].Transform = b[3] * move * b[2]
		end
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
		local wait = interval(st.root.Position, camCf, tanX, tanY, view, full)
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
			apply(st, dt, dead)
		end
	end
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
