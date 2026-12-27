-- LocalScript "CreepLife" -> StarterPlayerScripts
-- Оживляет существ в кэмпах (workspace.Creeps, строит Server.Heroes.Creeps): волков, вожака, кабанов, голема, тролля.
-- Только картинка на клиенте: сервер держит существо на суставах (Motor6D) неподвижным, здесь каждый кадр
-- задаётся Transform суставов. На бой, урон и попадания это не влияет.
--   ходьба и бег: лапы и руки шагают по скорости, тело покачивается; стоя — дышит, крутит головой, виляет хвостом;
--   замах (атрибуты Move, WindupAt, WindupLen): волк крадётся и сжимается перед прыжком, кабан роет землю копытом
--     (движения зверей — BeastPose), голем вскидывает руки над головой или заносит валун, тролль заносит дубину или запрокидывает голову перед рёвом;
--   удар (StrikeAt): бросок с укусом, разбег с опущенной головой, удар кулаками о землю, бросок валуна,
--     размах дубиной по кругу, рёв с раскинутыми руками;
--   ранен (HurtAt): вздрагивает; оглушён (StunUntil): шатается, голова болтается; голем раскрылся (ExposedUntil):
--     стоит согнувшись и тяжело дышит; ярость (Rage): движения быстрее и резче;
--   гибель (DieAt): волк валится на бок и лопается на кубики своего цвета (HitPunch.pop), кабан лопается сразу, великан
--     падает ничком и лопается на земле;
--   удар героя наклоняет и отбрасывает тело (HitPunch.bend).
-- Если на существе надета модель со скелетом (дочерняя модель «HD»), её кости называются как суставы и стоят в тех же
-- точках: они повторяют движение суставов, а тело целиком модель повторяет сама, потому что приварена к Body.
-- Существа Арены (Server.Trials.Monsters) двигаются здесь же: сервер помечает их меткой TrialCreep,
-- а высоту пола зала пишет в атрибут FloorY, лучи к земле им не нужны.
-- Движения крупные и не быстрые: на слабом компьютере (6–9 кадров в секунду) мелкое не видно.
--
-- Оси суставов — оси существа: перед -Z, правый бок +X, верх +Y. Поворот вокруг X положительный — вперёд-вверх
-- (рука или лапа уходит вперёд, тело задирает перед), вокруг Y положительный — влево, вокруг Z положительный —
-- правая рука в сторону (левая — отрицательный).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local sin, abs, max, min, clamp = math.sin, math.abs, math.max, math.min, math.clamp

-- Нагрузка: кого камера не видит, того не считаем; ближние двигаются каждый кадр, дальние реже.
-- Расстояния берутся из Config.Graphics (CreepView, CreepFull), в «Лёгкой графике» они короче.
local LiteMode = require(script.Parent:WaitForChild("LiteMode"))
local Punch = require(script.Parent:WaitForChild("HitPunch"))
local Beast = require(script.Parent:WaitForChild("BeastPose")) -- движения волков и кабанов
local Giant = require(script.Parent:WaitForChild("GiantPose")) -- шаг великанов
local Ogre = require(script.Parent:WaitForChild("OgrePose")) -- движения огра-щёголя
local Bank = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("SoundBank"))
local Forest = require(script.Parent:WaitForChild("ForestPose")) -- лагерный голем: клипы из Blender
local Clips = require(script.Parent:WaitForChild("BossClips")) -- кого ведёт BossLife
local CreepShow = require(script.Parent:WaitForChild("CreepShow")) -- когти, валуны, камни вокруг удара
local MID_STEP = 1 / 15 -- дальше CreepFull
local FAR_STEP = 1 / 8 -- последняя треть до CreepView
local MARGIN = 12 -- запас по краям экрана: великан и его дубина крупнее точки корня
local STRIKE = 0.55 -- сколько длится удар после StrikeAt
local DEATH_FALL = 0.5
local OGRE_FALL = 1.3 -- огр валится на спину и лежит; сервер убирает его через 1,5 с после гибели
local POP_AT = 0.1 -- кабан лопается сразу после белой вспышки, великан — когда упал
local LIE, LIE_MAX = 1.15, 1.3 -- волк падает на бок, лежит и лопается через столько; сервер убирает его через 1,5 с после гибели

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

-- Что не теряется, когда существо собирают заново: иначе удар показался бы дважды, а шаг дёрнулся
local KEEP = { "shown", "act", "actKey", "fadeFrom", "fadeAt", "fadeLen", "cycle", "giggleAt", "nextGiggle", "phase", "seed", "lastPos", "lastAt", "speed", "look", "popped", "seenWindup", "seenStrike", "gored", "strikes", "attacks", "yaw", "spin", "view", "slip", "fallAt", "row", "weights", "swing", "blow", "deadFrom" }

-- Состояние существа по тем деталям, что уже приехали. Приедет ещё одна — track соберёт его заново
local function build(model)
	local root, body = model:FindFirstChild("HumanoidRootPart"), model:FindFirstChild("Body")
	if not root or not body then
		return
	end
	-- босса Арены сервер называет сам (атрибут Look), зверя лагеря узнаём по деталям
	local look = model:GetAttribute("Look")
	local giant = model:FindFirstChild("ArmR") ~= nil
	if look then
		giant = look == "golem" or look == "troll" or look == "ogre"
	end
	local st = {
		model = model,
		root = root,
		body = body,
		joints = {},
		pose = {},
		giant = giant,
		boar = look == "boar" or not look and not giant and model:FindFirstChild("TuskL") ~= nil,
		golem = look == "golem" or not look and model:FindFirstChild("EyeL") ~= nil,
		phase = math.random(),
		seed = math.random() * 10,
		floorY = model:GetAttribute("FloorY"), -- пол зала Арены; у существ лагерей нет
		lastPos = root.Position,
		speed = 0,
		look = 0,
	}
	local hum = model:FindFirstChildOfClass("Humanoid")
	st.hip = hum and hum.HipHeight or 1
	st.size = body.Size
	st.ogre = look == "ogre"
	st.forest = st.giant and model:GetAttribute("Forest") == true -- голем лагеря; босс Арены остаётся прежним
	st.kind, st.height = st.forest and "forest" or st.golem and "golem" or "troll", st.hip + st.size.Y / 2 -- для GiantPose
	st.scale = st.giant and 1 or body.Size.Y / (st.boar and 1.9 or 1.6) -- высота тела из деталей при scale 1
	for _, name in ipairs(JOINTS) do
		local part = model:FindFirstChild(name)
		local m = part and part:FindFirstChild(name)
		if m and m:IsA("Motor6D") then
			st.joints[name] = m
		end
		-- поза нужна и тому суставу, который ещё не приехал: движения считаются для всего тела сразу
		st.pose[name] = { 0, 0, 0, 0, 0, 0 } -- сдвиг x, y, z и повороты вокруг x, y, z (сглаженные)
	end
	if not st.joints.Body then
		return -- сустав тела ещё в пути или это старая модель на сварках
	end
	if not st.giant then -- где на самом деле стоят суставы каркаса, в осях туловища
		st.hinge = {}
		local head = st.joints.Head
		for name, m in pairs(st.joints) do
			if m.Part0 == body then
				st.hinge[name] = m.C0.Position
			elseif head and m.Part0 == head.Part1 then
				st.hinge[name] = (head.C0 * head.C1:Inverse() * m.C0).Position
			end
		end
	end
	-- спина, колени, стопы и пасть, у великана локти, пальцы и лицо: такие кости есть только у подробной модели
	st.extra = st.ogre and Ogre.BONES or st.giant and Giant.extra(st.kind) or Beast.extra(st.boar)
	for _, name in ipairs(st.giant and Giant.NAMES or {}) do
		st.pose[name] = st.pose[name] or { 0, 0, 0, 0, 0, 0 }
	end
	for name in pairs(st.giant and {} or st.extra) do
		st.pose[name] = { 0, 0, 0, 0, 0, 0 }
	end
	-- цвета для хлопка: у погибшего сервер красит детали в серый
	local head = model:FindFirstChild("Head")
	st.colors = { body.Color, head and head.Color or body.Color, body.Color:Lerp(Color3.new(1, 1, 1), 0.25) }
	local old = creeps[model]
	for _, name in ipairs(old and KEEP or {}) do
		if old[name] ~= nil then
			st[name] = old[name]
		end
	end
	if old and model:GetAttribute("DieAt") then
		st.colors = old.colors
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
	if st.ogre then
		st.bones = Ogre.bones(hd, st.body) -- отставшие кости соберут список заново (track)
		return
	end
	local bones, n, more, all = {}, 0, 0, 0
	for _, d in ipairs(hd:GetDescendants()) do
		if d:IsA("Bone") and d.Name ~= "Body" and (st.joints[d.Name] or st.extra and st.extra[d.Name]) then
			d.Transform = CFrame.identity
			bones[d.Name] = d
			if st.joints[d.Name] then
				n += 1
			else
				more += 1
			end
		end
	end
	local need = 0
	for name in pairs(st.joints) do
		need += name ~= "Body" and 1 or 0
	end
	for _ in pairs(st.extra or {}) do
		all += 1
	end
	if (n < need or more > 0 and more < all) and now < (st.bonesBy or math.huge) then
		st.bonesBy = st.bonesBy or now + 5 -- доехали не все кости: ждём ещё, но не дольше 5 с
		return
	end
	st.bones = {}
	st.knees = all > 0
	for name in pairs(st.extra or {}) do -- без кончика хвоста или пасти лапы и спина всё равно гнутся
		if name ~= "TailTip" and name ~= "Tail" and name ~= "EarL" and name ~= "EarR" and name ~= "Jaw" and not bones[name] then
			st.knees = false
		end
	end
	st.model:SetAttribute("Bones", n .. "+" .. more .. "/" .. all) -- для проверки в Studio: у волка 7+12/12, у тролля 5+30/30
	for name, d in pairs(bones) do
		local r = st.body.CFrame:ToObjectSpace(d.WorldCFrame).Rotation
		st.bones[name] = { d, r, r:Inverse() }
	end
end

-- По этим деталям видно, кто перед нами и что у него двигается
local NEEDED = { HumanoidRootPart = true, TuskL = true, EyeL = true }
for _, name in ipairs(JOINTS) do
	NEEDED[name] = true
end

local arrivals = {} -- [модель] = подписка на детали, которые ещё едут с сервера

-- Существо приходит на клиент по частям, на медленном интернете деталь может отстать на сколько угодно.
-- Ждать её не нужно: оживляем то, что есть, а с каждой новой деталью или суставом собираем заново.
local function track(model)
	if arrivals[model] or not model:IsA("Model") or Clips.has(model:GetAttribute("Look")) then -- босса с клипами ведёт BossLife
		return
	end
	local queued = false
	arrivals[model] = model.DescendantAdded:Connect(function(d)
		if d:IsA("Bone") then -- кость подробной модели отстала: findBones поищет ещё раз
			local st = creeps[model]
			if st and (st.joints[d.Name] or st.extra and st.extra[d.Name]) then
				st.bones, st.bonesBy, st.nextLook = nil, nil, nil
			end
			return
		end
		local part = d:IsA("BasePart") and d.Parent == model and NEEDED[d.Name]
		local joint = d:IsA("Motor6D") and d.Parent and d.Parent.Parent == model and NEEDED[d.Name]
		if queued or not (part or joint or d:IsA("Humanoid")) then
			return
		end
		queued = true -- детали приходят пачкой: собираем один раз на всю
		task.defer(function()
			queued = false
			if arrivals[model] then
				build(model)
			end
		end)
	end)
	build(model)
end

local function untrack(model)
	creeps[model] = nil
	if arrivals[model] then
		arrivals[model]:Disconnect()
		arrivals[model] = nil
	end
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

-- То же раз за обновление существа: поворот, поза и шея спрашивают об одном
local function heroNear(st)
	if st.heroAt == nil or st.heroAt ~= st.lastAt then
		st.heroAt, st.hero = st.lastAt or 0, nearestCharacter(st.root.Position)
	end
	return st.hero
end

------------------------------------------------------------------
-- Куда существо развёрнуто на экране
------------------------------------------------------------------
-- Humanoid разворачивает корень туда, куда идёт: волк после укуса показывал игроку спину и бросок обрывался. Поэтому
-- картинка стоит в месте корня, а смотрит сама: волк у героя держит его в поле зрения, отскакивает и кружит лицом к
-- нему, и все поворачиваются с разгоном, а не рывком. Корень, удары и попадания остаются за сервером.
local FACE_FAR = 17 -- дальше волк бежит туда, куда бежит
local REACH, REACH_FROM = 5, 5.5 -- дотягивание укуса и расстояние до героя, с которого достаёт и так
local REACH_CAMP = 2 -- в лагере волк за бегущим в замахе не гонится, а меч сервер меряет до корня: далеко от него не отходит
local LEASH = 3 -- и вместе с самим броском тело там не дальше этого от корня
local AWAY = 10 -- быстрее этого после укуса уже убегает, а не пятится
local AIM_AT, AIM_IN = 0.12, 0.25 -- за столько до укуса уже смотрит на героя и столько к нему доворачивает
local FACE_LOCK = 0.26 -- в самом броске не доворачивает
local SORE = 0.4 -- столько после удара не меняет направление
local WOLF_TURN, WOLF_TURN_RUN = 9, 13 -- рад/с на месте и на бегу: быстрее волк разворачивался за 0,15 с, и лапы с хвостом дёргались
local function wrapped(a)
	return (a + math.pi) % (2 * math.pi) - math.pi
end
-- Дотянулся прыжком — там и приземлился. Картинка остаётся впереди корня (slip) и возвращается к нему шагом: раньше
-- дотягивание гасло само, и волка за кадр утаскивало назад на 4 студа
local SLIP_BACK, SLIP_STAY = 8, 0.5 -- скорость, с которой отходит, и сколько после укуса стоит на месте
local function land(st)
	local by = CFrame.Angles(0, st.yaw, 0) * Vector3.new(0, 0, -st.reach)
	st.slip = (st.slip or Vector3.zero) + by
	for name, p in pairs(st.pose) do
		if name == "Body" or string.sub(name, 1, 3) == "Paw" then
			p[3] += st.reach
		end
	end
	st.reach = 0
	local g = st.gait
	if g then
		g.was += by
		for _, p in pairs(g.paw) do
			p.plant = p.plant and p.plant + by
		end
	end
end
local function slide(st, since, dt)
	local far = st.slip.Magnitude
	local pos = st.root.Position
	local ran = st.slipAt and (pos - st.slipAt) / max(dt, 1e-3) or Vector3.zero
	st.slipAt = pos
	if far < 0.03 or far > 14 or ran.Magnitude > 60 then
		st.slip, st.slipAt, st.slipV = nil, nil, nil
		return
	end
	local v = ran:Dot(st.slip.Unit) -- плюс — корень сам догоняет картинку
	st.slipV = (st.slipV or 0) + (v - (st.slipV or 0)) * min(1, dt * 10)
	v = min(v, st.slipV) -- корень встал — догонять нечем
	local back = v > 0 and max(since > SLIP_STAY and SLIP_BACK or 0, v * 0.8) or since > SLIP_STAY and max(1.5, SLIP_BACK + v) or 0
	st.slip *= 1 - min(1, min(back, far * 6) * dt / far)
end
-- Волк идёт только вперёд или прямо назад. Отходит от героя — становится вдоль своего хода задом и держит героя
-- взглядом (голову поворачивает BeastPose), а не едет боком. to — где герой; nil — не пятится
local BACK_ALONG = 1.15 -- уходит ещё круче вбок — разворачивается и бежит вперёд мордой
local function backward(st, to)
	local go = st.gait and st.view and st.view:VectorToWorldSpace(st.gait.v)
	local v = go and go.Magnitude / st.scale or 0
	if v < 1 then
		return nil
	end
	local off = wrapped(math.atan2(go.X, go.Z) - to)
	if math.abs(off) > BACK_ALONG then
		return v > 3 and math.atan2(-go.X, -go.Z) or nil
	end
	return to + off * clamp((v - 1) / 2, 0, 1)
end
local function face(st, srv, dt)
	local cf = st.root.CFrame
	local look = cf.LookVector
	local want, stiff = math.atan2(-look.X, -look.Z), st.giant and 9 or 15
	local turn = 40 -- предел скорости поворота, рад/с
	if not st.giant and not st.boar then
		local hero = heroNear(st)
		if st.slip then
			slide(st, srv - (attr(st.model, "StrikeAt") or 0), dt)
		end
		local d = hero and hero.Position - cf.Position - (st.slip or Vector3.zero)
		local far = d and Vector3.new(d.X, 0, d.Z).Magnitude or math.huge
		st.near = far < FACE_FAR
		st.reachTo, st.leash = 0, not st.floorY and LEASH or nil
		if st.near and far > 1.2 then
			local wAt, sAt = attr(st.model, "WindupAt"), attr(st.model, "StrikeAt")
			local since = sAt and srv - sAt or 9
			local to = math.atan2(-d.X, -d.Z)
			-- На экране волк отстаёт от сервера, а свой герой чуть впереди: на бегу укус приходил бы за несколько студов до
			-- пасти. Видимый прыжок дотягивается до героя, не дальше REACH: мимо — так и видно, что мимо
			local len = attr(st.model, "WindupLen") or 1
			local bites = since < 0.3 or wAt and srv - wAt > len - 0.12
			-- с прошлого броска картинка могла ещё не вернуться к корню: вместе не дальше REACH
			local most = st.floorY and max(0, REACH - (st.slip and st.slip.Magnitude or 0)) or REACH_CAMP
			st.reachTo = bites and clamp(far - REACH_FROM * st.scale, 0, most) or 0
			local sore = srv - (attr(st.model, "HurtAt") or 0)
			if since < FACE_LOCK and st.yaw then
				want = st.yaw
			elseif sore >= 0 and sore < SORE and st.yaw then
				-- отброшен ударом: ход сейчас не его, по нему не разворачивается. Иначе в серии ударов его крутило туда-сюда
				want, turn = math.abs(wrapped(to - st.yaw)) < 1.6 and to or st.yaw, 5
			elseif since < 0.78 and not (st.gait and st.gait.v.Magnitude > AWAY * st.scale) or wAt and st.speed < 6 * st.scale then
				want, turn = backward(st, to) or to, 13 -- доворачивается перебором лап, а не рывком
			else -- стоя и крадучись смотрит на героя; чем быстрее идёт, тем больше корпус по ходу: боком и задом не бегает
				local go = st.gait and st.view and st.view:VectorToWorldSpace(st.gait.v) or Vector3.zero
				local off = clamp((st.speed / st.scale - 2) / 5, 0, 1)
				if off > 0 and go.Magnitude > 1 then
					want = math.atan2(-go.X, -go.Z)
				end
				local most = off * 2.6
				if wAt then -- гонится в замахе: корпус по ходу, к самому укусу — на героя
					most *= clamp((len - AIM_AT - (srv - wAt)) / AIM_IN, 0, 1)
				end
				want = not wAt and st.speed < AWAY * st.scale and backward(st, to) or to + clamp(wrapped(want - to), -most, most)
				turn, stiff = 8 + (since < 1.1 and 11 or 5) * off, 15 + (since < 1.1 and 11 or 5) * off -- убегая после серии, разворачивается резче; на бегу разворачивается вместе с ходом, иначе полсекунды скользит боком
			end
		end
	elseif not st.dashing and not attr(st.model, "WindupAt") and not st.acting and (st.boar or st.speed < 9) then
		-- кабан и великан пятятся от героя, не показывая спину; замах и удар смотрят туда, куда бьёт сервер
		local sAt, dash = attr(st.model, "StrikeAt"), attr(st.model, "DashUntil") or 0
		local hero = srv - (sAt or 0) > 0.8 and srv > dash + (st.boar and 0.6 or 0.9)
			and (attr(st.model, "StunUntil") or 0) < srv and heroNear(st)
		local d = hero and hero.Position - cf.Position
		if st.boar and st.floorY then -- на арене сервер сам водит его по дуге рылом вперёд (trot в Monsters)
			stiff, turn = 24, 5
		elseif d and Vector3.new(d.X, 0, d.Z).Magnitude < (st.boar and 20 or 14) then
			local to = math.atan2(-d.X, -d.Z)
			want, stiff = to, st.boar and 14 or 6
			turn = 5 -- проскочив мимо героя, разворачивается шагами, а не волчком
			local go = st.boar and st.gait and st.view and st.view:VectorToWorldSpace(st.gait.v)
			if go and go.Magnitude > 2.5 then -- кабан идёт только вперёд, на героя косится одной головой
				want = math.atan2(-go.X, -go.Z)
			end
		elseif st.boar then
			if st.speed < 4 and srv < dash + 3 then -- оглушён после тарана: стоит, как остановился
				want = st.yaw or want
			end
			turn = 7 -- герой далеко: бежит, куда идёт, а не задом
		end
	end
	if not st.giant and not st.boar then
		turn = min(turn, WOLF_TURN + (WOLF_TURN_RUN - WOLF_TURN) * clamp(st.speed / st.scale / 6 - 1, 0, 1))
	end
	if st.boar and attr(st.model, "WindupAt") then
		turn = 5.5 -- тяжёлый: полный разворот укладывается в замах
	end
	if st.reachTo == 0 and (st.reach or 0) > 0.05 and st.yaw then
		land(st)
	end
	local rams = st.dashing and srv < (attr(st.model, "DashUntil") or 0)
	if st.dashing and not rams then
		turn = 7 -- таран кончился, тело ещё летит: сервер уже разворачивает корень, а картинка крутилась за ним волчком
	end
	if not st.yaw or rams or dt > 0.2 then
		st.yaw, st.spin = want, 0
	else
		-- пружина без перелёта, шагами не длиннее 1/60: на слабом устройстве не раскачивается
		local n = math.ceil(dt * 60)
		for _ = 1, n do
			local h = dt / n
			local off = wrapped(want - st.yaw)
			if not st.giant and abs(off) > 2 and off * st.spin < 0 and abs(st.spin) > 3 then
				off += st.spin > 0 and 2 * math.pi or -2 * math.pi -- начал разворот в одну сторону — в ней и заканчивает
			end
			st.spin += (off * stiff * stiff - 2 * stiff * st.spin) * h
			st.spin = clamp(st.spin, -turn, turn)
			st.yaw += st.spin * h
		end
		st.yaw = wrapped(st.yaw)
	end
	if st.boar then
		local hero = heroNear(st)
		st.near = hero ~= nil and not st.dashing and srv - (attr(st.model, "DashUntil") or 0) > 0.9
	end
	st.view = CFrame.new(cf.Position + (st.slip or Vector3.zero)) * CFrame.Angles(0, st.yaw, 0)
end

------------------------------------------------------------------
-- Звери: волк, вожак, кабан
------------------------------------------------------------------
-- сами движения — в BeastPose
local function poseBeast(st, now, srv, dt)
	local ch, yaw = heroNear(st), nil
	if ch then
		local d = st.view:VectorToObjectSpace(ch.Position - st.root.Position)
		yaw = math.atan2(-d.X, -d.Z)
	end
	Beast.pose(st, now, srv, dt, want, yaw)
end

------------------------------------------------------------------
-- Великаны: голем, тролль
------------------------------------------------------------------
local function poseGiant(st, now, srv, dt)
	local m = st.model
	local rage = m:GetAttribute("Rage") == true
	local B, H = want("Body"), want("Head")
	local AL, AR, LL, LR = want("ArmL"), want("ArmR"), want("LegL"), want("LegR")

	-- шаг — в GiantPose; стоя: глубоко дышит, руки чуть покачиваются, оглядывается
	local idle = 1 - st.gait.go
	local breath = sin(now * 1.3 + st.seed)
	-- герой рядом: великан не стоит истуканом, а переминается, поводит плечами и примеривается к удару
	local busy = attr(m, "WindupAt") or srv - (attr(m, "StrikeAt") or 0) < 1 or (attr(m, "ExposedUntil") or 0) > srv or (attr(m, "StunUntil") or 0) > srv
	st.guard = (st.guard or 0) + ((not busy and heroNear(st) and 1 or 0) - (st.guard or 0)) * min(1, dt * 5)
	local g, sway, beat = st.guard, sin(now * 2.3 + st.seed), max(0, sin(now * 4.6 + st.seed * 2))
	B[1] += sway * 0.22 * g * idle
	B[2] -= (0.12 + 0.10 * beat) * g
	B[4] -= 0.12 * g
	B[5] += sway * 0.13 * g
	B[6] -= sway * 0.05 * g
	H[4] += 0.10 * g
	H[5] -= sway * 0.10 * g
	if st.golem then -- разминает кулаки: то один, то другой
		AL[4] += (0.45 + 0.35 * sway) * g
		AR[4] += (0.45 - 0.35 * sway) * g
		AL[6] -= 0.18 * g
		AR[6] += 0.18 * g
	else -- покачивает занесённой дубиной
		AR[4] += (0.75 + 0.35 * beat) * g
		AR[6] += 0.20 * g
		AL[4] += (0.30 - 0.25 * sway) * g
		AL[6] -= 0.30 * g
	end
	B[2] += breath * 0.08 * idle
	B[4] += breath * 0.03 * idle
	AL[6] -= (0.08 + breath * 0.04) * idle
	AR[6] += (0.08 + breath * 0.04) * idle
	if idle > 0.3 then
		local ch = heroNear(st)
		local d = ch and st.view:VectorToObjectSpace(ch.Position - st.root.Position)
		local yaw = d and math.atan2(-d.X, -d.Z) or sin(now * 0.3 + st.seed) * 0.35
		st.look += (clamp(yaw, -0.6, 0.6) - st.look) * min(1, dt * 2)
		H[5] += st.look * idle
	end
	if rage then
		B[4] -= 0.12
		H[4] -= 0.15
		B[1] += sin(now * 19) * 0.05
	end

	-- локти, кулаки и лицо: рядом с героем хмурится, рычит и сжимает кулаки
	for _, name in ipairs(Giant.NAMES) do
		want(name)
	end
	Giant.grip(st.kind, target)
	local FL, FR, KL, KR, J, F = want("ForeL"), want("ForeR"), want("CurlL"), want("CurlR"), want("Jaw"), want("Face")
	FL[4] += (0.75 + 0.2 * sway) * g
	FR[4] += (st.golem and 0.75 - 0.2 * sway or 0.35) * g
	KL[1] += 0.6 * g
	KL[2] += 0.7 * g
	KR[1] += st.golem and 0.6 * g or 0
	KR[2] += st.golem and 0.7 * g or 0
	F[3] += 0.7 * g + (rage and 0.3 or 0)
	J[4] += (0.10 + 0.08 * beat) * g + (rage and 0.12 or 0)
	local blink = (now * 0.27 + st.seed) % 1 -- моргает
	F[1] += max(0, 1 - abs(blink - 0.5) / 0.018)

	local move = m:GetAttribute("Move")
	local wAt, wLen = attr(m, "WindupAt"), attr(m, "WindupLen")
	if wAt and wLen then
		local e = smooth((srv - wAt) / max(0.25, wLen * 0.7))
		F[3] += e
		J[4] += (move == "roar" and 0.12 or 0.3) * e
		KL[1] += e
		KL[2] += e
		KR[1] += st.golem and e or 0
		if move == "slam" or move == "throw" then
			FL[4] += (move == "slam" and 0.7 or 0.4) * e
			FR[4] += 0.7 * e
		elseif move == "sweep" then
			FL[4] += 0.9 * e
			FR[4] += 0.3 * e
		elseif move ~= "roar" then -- дубина за головой: рука согнута
			FR[4] += 0.95 * e
			FL[4] += 0.6 * e
		end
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
		local shout = hit(age, STRIKE + (move == "roar" and 0.45 or 0.1), 0.06) -- рявкает в удар, рука распрямляется хлыстом
		J[4] += (move == "roar" and 0.68 or 0.5) * shout
		F[3] += shout
		KL[1] += shout
		FL[4] -= (0.5 * g + 0.15) * shout
		FR[4] -= (0.35 * g + 0.15) * shout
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
		KL[1] -= 0.8 -- пальцы разжались, челюсть отвисла
		KR[1] -= 0.8
		J[4] += 0.3
		F[2] += 0.6
	end

	-- Оглушён или отброшен: шатается
	if (attr(m, "StunUntil") or 0) > srv then
		B[6] += sin(srv * 3.5) * 0.12
		B[4] += 0.12
		H[5] += sin(srv * 2.7) * 0.35
		AL[6] -= 0.35
		AR[6] += 0.35
		J[4] += 0.35
		F[1] += 0.45
		F[2] += 0.5
	end
end

-- Лагерный голем: сами движения — в ForestPose
local function poseForest(st, now, srv, dt)
	local hero = heroNear(st)
	local d = hero and st.view:VectorToObjectSpace(hero.Position - st.root.Position)
	Forest.pose(st, now, srv, dt, d and math.atan2(-d.X, -d.Z))
end

------------------------------------------------------------------
-- Ранение и гибель (поверх всего)
------------------------------------------------------------------
local function poseHurt(st, srv)
	local hAt = attr(st.model, "HurtAt")
	if not hAt or not st.giant then
		return -- зверь корчится сам, см. BeastPose
	end
	local k = hit(srv - hAt, 0.35, 0.06)
	if k <= 0 then
		return
	end
	local B, H = want("Body"), want("Head")
	local side = st.seed % 2 < 1 and 1 or -1
	B[4] += 0.16 * k
	B[3] += 0.45 * k
	B[5] += side * 0.22 * k
	H[5] += side * 0.35 * k
	H[6] -= side * 0.15 * k
	want("Jaw")[4] += 0.45 * k -- вскрикнул и зажмурился
	want("Face")[1] += 0.9 * k
	want("Face")[3] += 0.6 * k
	want("ArmL")[6] -= 0.35 * k
	want("ArmR")[6] += 0.35 * k
	B[6] += (st.seed % 2 < 1 and 1 or -1) * 0.08 * k
	H[4] += 0.25 * k
end

-- Пора ли лопнуть: после белой вспышки и не раньше, чем долетит заряд посоха
local function popNow(st, srv, now)
	local dAt = attr(st.model, "DieAt")
	if not dAt or not Punch.arrived(st.model, now) then
		return false
	end
	if not st.giant and st.knees and Beast.falls(st.boar) then
		st.fallAt = st.fallAt or srv
		return srv - st.fallAt >= LIE or srv - dAt >= LIE_MAX
	end
	return srv - dAt >= (st.ogre and OGRE_FALL or st.giant and DEATH_FALL or POP_AT)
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
	want("Face")[1] += k
	want("Jaw")[4] += 0.4 * k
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
	st.under = {} -- земля под каждой лапой, для BeastPose и GiantPose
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
	local cf = st.view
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
			st.under[st.giant and sole.name or string.sub(sole.name, 4)] = g
			lo, hi, sum = min(lo, g), max(hi, g), sum + g
			if sole.pivot.Z < 0 then front += g else back += g end
			if sole.pivot.X < 0 then left += g else right += g end
			spanZ, spanX = max(spanZ, abs(sole.pivot.Z) * 2), max(spanX, abs(sole.pivot.X) * 2)
		end
		if st.giant then
			lift = lo + (hi - lo) * 0.3 -- великан стоит прямо, верхняя по склону нога согнута
		else
			lift = sum / #st.soles
			pitch = clamp(math.atan2((front - back) / 2, spanZ), -1, 1)
			roll = clamp(math.atan2((right - left) / 2, spanX), -0.55, 0.55)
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

local poseOgre -- объявлена ниже
local function setJoint(st, name, move)
	if st.joints[name] then -- сустав может быть ещё в пути
		st.joints[name].Transform = move
	end
	local b = st.bones and st.bones[name]
	if b then
		b[1].Transform = b[3] * move * b[2]
	end
end

-- Лагерный голем: тело на земле, стопы лежат по склону
local function applyForest(st, now, dt)
	groundBase(st, dt)
	local body = CFrame.new(0, st.lift, 0) * Forest.body(st)
	local bend = Punch.bend(st.model, st.view, st.height, now)
	if bend then
		body = bend * body
	end
	local tilt = {}
	for _, sole in ipairs(st.grounded and st.soles or {}) do -- точки подошвы: слева носок и пятка, справа носок и пятка
		local p = sole.points
		local long, wide = p[2].at.Z - p[1].at.Z, p[3].at.X - p[1].at.X
		tilt[sole.name] = { (p[1].g + p[2].g + p[3].g + p[4].g) / 4, math.atan2((p[1].g + p[3].g - p[2].g - p[4].g) / 2, long),
			math.atan2((p[3].g + p[4].g - p[1].g - p[2].g) / 2, wide) }
	end
	body = Forest.solve(st, body, function(leg)
		local g = tilt[leg]
		if g then
			return g[1], clamp(g[2], -0.6, 0.6), clamp(g[3], -0.5, 0.5)
		end
		return 0, 0, 0
	end, function(name, own, whole)
		local m, b = st.joints[name], st.bones and st.bones[name]
		if m then
			local pivot = CFrame.new(m.C0.Position)
			m.Transform = pivot:Inverse() * whole * pivot
		end
		if b then
			b[1].Transform = b[3] * own * b[2]
		end
	end)
	setJoint(st, "Body", st.root.CFrame:ToObjectSpace(st.view).Rotation * body)
end

local function apply(st, now, dt, dead, far)
	-- Сглаживание: резкие смены (отмена замаха тычком) не дёргают, удары всё равно видны
	-- в самом ударе догоняем позу быстрее: он должен хлестнуть, а не проплыть
	local sAt = attr(st.model, "StrikeAt")
	local since = sAt and workspace:GetServerTimeNow() - sAt or 1
	local a = dead and 1 or min(1, dt * (st.quick and 48 or since < 0.2 and 34 or 16))
	for name, p in pairs(st.pose) do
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
	if st.forest then
		applyForest(st, now, dt)
		return
	end
	groundBase(st, dt)

	local b = st.pose.Body
	if not dead then
		b = table.create(6)
		for i = 1, 6 do
			b[i] = Beast.full(st, "Body", i)
		end
	end
	-- тело, поданное вперёд, назад или вбок, едет вдоль склона, а не по горизонтали: иначе зверь, оседая, уходил в гору
	local along = (dead or st.giant) and 0 or math.tan(st.roll) * b[1] - math.tan(st.pitch) * b[3]
	local body = CFrame.new(b[1], b[2] + st.lift + along, b[3])
	if not dead then
		body *= CFrame.Angles(st.pitch, 0, st.roll)
	end
	body *= CFrame.Angles(b[4], b[5], b[6])
	local bend = st.giant and Punch.bend(st.model, st.view, st.hip + st.size.Y / 2, now)
	if bend then
		body = bend * body
	end
	local turn = st.root.CFrame:ToObjectSpace(st.view) -- сустав тела считает от корня, а поза — от st.view
	if not st.slip then
		turn = turn.Rotation
	end
	if not st.giant then
		-- удар сдвигает зверя целиком, вместе с лапами, а тело только чуть кренит
		local by, axis, angle = Punch.shove(st.model, st.view, now)
		local k = min(1, dt * 30)
		st.shove = (st.shove or Vector3.zero):Lerp(by or Vector3.zero, k)
		st.heel = (st.heel or Vector3.zero):Lerp(by and axis * angle or Vector3.zero, k)
		if not dead and st.heel.Magnitude > 1e-3 then
			body = CFrame.fromAxisAngle(st.heel.Unit, st.heel.Magnitude) * body
		end
		turn *= CFrame.new(st.shove)
		local function under(leg)
			-- лучи падают у сустава каркаса, а стопа стоит чуть в стороне: на склоне это другая высота
			local foot, joint = Beast.skeleton(st.boar).at["Paw" .. leg].Z, string.sub(leg, 1, 1) == "F" and -1.325 or 1.075
			local g = st.grounded and st.under[leg]
			return g and g - math.tan(st.pitch) * (foot - joint) * st.scale -- нет ноги у модели — нет и поправки
		end
		if not dead then
			body = Beast.settle(st, body, st.pitch, under)
		end
		setJoint(st, "Body", turn * body)
		Beast.solve(st, body, st.pitch, under, function(name, own, whole)
			local m, b = st.joints[name], st.bones and st.bones[name]
			if m then
				m.Transform = whole
			end
			if b then
				b[1].Transform = b[3] * (st.knees and own or whole) * b[2]
			end
		end)
		return
	end
	for name in pairs(st.joints) do
		if name ~= "Body" and string.sub(name, 1, 3) ~= "Leg" then
			local p = {}
			for i = 1, 6 do
				p[i] = dead and st.pose[name][i] or Beast.full(st, name, i)
			end
			setJoint(st, name, CFrame.new(p[1], p[2], p[3]) * CFrame.Angles(p[4], p[5], p[6]))
		end
	end
	if st.knees then
		for _, name in ipairs({ "ForeL", "ForeR", "HandL", "HandR" }) do
			local p = st.pose[name]
			setJoint(st, name, CFrame.Angles(p[4], p[5], p[6]))
		end
		Giant.fine(st.kind, st.pose, function(name, move)
			setJoint(st, name, move)
		end)
	end
	local step = {} -- [нога] = поворот в бедре, при котором стопа стоит на своём месте
	if not dead then
		Giant.legs(st, body, function(name)
			return st.grounded and st.under[name] or 0
		end, function(name, move)
			step[name] = move
		end)
	end
	for _, sole in ipairs(st.soles) do
		local p = st.pose[sole.name]
		local move = (step[sole.name] or CFrame.identity) * CFrame.new(p[1], p[2], p[3]) * CFrame.Angles(p[4], p[5], p[6])
		if st.grounded and not dead then
			local buried = 0
			for _, point in ipairs(sole.points) do
				local at = body * (sole.pivot + move * (point.at - sole.pivot))
				buried = max(buried, point.at.Y + point.g - at.Y)
			end
			if buried > 0 then
				local up = body:VectorToObjectSpace(Vector3.new(0, min(buried, 2.4), 0))
				move = CFrame.new(up) * move
			end
		end
		setJoint(st, sole.name, move)
	end
	setJoint(st, "Body", turn * body)
end

------------------------------------------------------------------
-- Огр-щёголь: клипы из Blender (OgrePose). Приём называет сервер атрибутами Act, ActAt, ActLen (OgreFight), а стойку, шаг,
-- бег и хихиканье выбираем здесь
------------------------------------------------------------------
local WALK_SPEED, RUN_SPEED, RUN_FROM = 3.4, 13, 6.5 -- с какой скоростью сняты шаг и бег; быстрее RUN_FROM бежит
local SHARP = { Hit = 0.03, Smash = 0.03, Spin = 0.05, Grab = 0.03, Throw = 0.03, Punch = 0.03, Miss = 0.05, Drop = 0.08, Bite = 0.06 }
local FADE = 0.16
local FLESH = { Chest = true, Head = true, Jaw = true, Belly = true, Chin = true } -- хихикает и вздрагивает только верх, приём не сбивается
local GIGGLES, GIGGLE_GAP = { "OgreGiggle1", "OgreGiggle2", "OgreGiggle3", "OgreGiggle4" }, { 2.2, 5.5 }
local QUIET = { Bite = true, Laugh = true, Stun = true, Death = true } -- тут рот занят
local HOLD_AT = CFrame.new(0, 0.1, -4.95) * CFrame.Angles(0, math.pi, 0) -- как в OgreFight

-- Что играть: имя клипа, время в нём, с какого мига (новый миг — новый клип)
local function ogreClip(st, srv, dt)
	local m = st.model
	local dAt = attr(m, "DieAt")
	if dAt then
		return "Death", srv - dAt, dAt
	end
	if (attr(m, "StunUntil") or 0) > srv then
		return "Stun", srv, 0
	end
	local act, at = m:GetAttribute("Act"), attr(m, "ActAt")
	local len = act and at and Ogre.length(act)
	if len then
		local t, slow = max(0, srv - at), attr(m, "ActLen")
		if act == "Bite" then
			return act, t, at
		elseif slow then -- замах растянут на своё время и ждёт удара, даже если тот задержался в пути
			if t < slow + 0.5 then
				return act, min(t / slow, 1) * len, at
			end
		elseif t < len then
			return act, t, at
		end
	end
	local bare = st.caneAway
	if st.speed > 1.2 then
		local run = st.speed > RUN_FROM
		st.cycle = ((st.cycle or 0) + dt * st.speed / (run and RUN_SPEED or WALK_SPEED)) % 1000
		return run and "Run" or "Walk", st.cycle, 0
	end
	return bare and "Bare" or heroNear(st) and "Guard" or "Idle", srv, 0
end

-- Трость: в кулаке, летит, лежит на песке или возвращается
local function moveCane(st, pose, body, srv)
	local hd = st.model:FindFirstChild("HD")
	local part = hd and hd:FindFirstChild("Cane")
	local j = part and part:FindFirstChild("Cane")
	if not j then
		return
	end
	local m = st.model
	local hand = Ogre.cane(pose)
	local at, back, to, len = attr(m, "CaneAt"), attr(m, "CaneBack"), m:GetAttribute("CaneTo"), attr(m, "CaneLen")
	st.caneAway = at ~= nil and to ~= nil and srv >= at and not (back and srv >= back)
	if not st.caneAway then
		st.caneFrom = nil
		j.Transform = j.C0:Inverse() * hand
		return
	end
	local world = st.root.CFrame * body
	st.caneFrom = st.caneFrom or world * hand
	local from, u = st.caneFrom, (srv - at) / (len or 0.5)
	local dir = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
	local look = CFrame.lookAt(Vector3.zero, dir.Magnitude > 0.1 and dir or Vector3.zAxis)
	local floor = st.floorY or CreepShow.ground(to).Y
	local rest = CFrame.new(to.X, floor + 0.55, to.Z) * look * CFrame.Angles(-math.pi / 2, 0, 0) -- лежит черепом от огра
	local cf
	if back and srv > back - 0.3 then
		local k = clamp((srv - back + 0.3) / 0.3, 0, 1)
		local goal = world * hand
		cf = CFrame.new(rest.Position:Lerp(goal.Position, k) + Vector3.new(0, 10 * k * (1 - k), 0)) * look * CFrame.Angles((1 - k) * 8 - math.pi / 2, 0, 0)
	elseif u >= 1 then
		cf = rest
	else
		cf = CFrame.new(from.Position:Lerp(rest.Position, u) + Vector3.new(0, 6 * u * (1 - u), 0)) * look
			* CFrame.Angles(-math.pi / 2 - (1 - u) * 6 * math.pi, 0, 0)
	end
	j.Transform = j.C0:Inverse() * world:ToObjectSpace(cf)
end

local function giggle(st, name, now)
	if QUIET[name] or not heroNear(st) then
		st.nextGiggle = max(st.nextGiggle or 0, now + 0.8)
	elseif now >= (st.nextGiggle or 0) then
		local pick = math.random(1, #GIGGLES - 1)
		pick = pick >= (st.lastGiggle or #GIGGLES) and pick + 1 or pick -- не тот же, что в прошлый раз
		st.lastGiggle, st.giggleAt = pick, now
		st.nextGiggle = now + Ogre.length("Giggle") + GIGGLE_GAP[1] + math.random() * (GIGGLE_GAP[2] - GIGGLE_GAP[1])
		Bank.at(GIGGLES[pick], st.body.Position, { pitch = Bank.Sfx[GIGGLES[pick]].pitch, far = 90, life = 5 })
	end
	return st.giggleAt and now - st.giggleAt or 9
end

-- Кто в лапах: на экране герой качается вместе с грудью огра. Место и якорь на сервере, здесь только картинка
local function carryHero(st, pose, body)
	local id = attr(st.model, "HeldId")
	local p = id and Players:GetPlayerByUserId(id)
	local root = p and p.Character and p.Character:FindFirstChild("HumanoidRootPart")
	if root and root.Anchored then
		root.CFrame = st.root.CFrame * body * Ogre.place(pose, "Chest") * CFrame.new(-Ogre.AT.Chest) * HOLD_AT
	end
end

function poseOgre(st, now, srv, dt, far)
	local name, t, key = ogreClip(st, srv, dt)
	st.acting = key ~= 0
	local pose = Ogre.clip(name, t)
	if st.act ~= name or st.actKey ~= key then
		if st.shown then
			st.fadeFrom, st.fadeAt, st.fadeLen = st.shown, now, SHARP[name] or FADE
		end
		st.act, st.actKey = name, key
		if name == "Laugh" and srv - key < 0.5 then
			Bank.at("OgreLaugh", st.body.Position, { pitch = Bank.Sfx.OgreLaugh.pitch, life = 6 })
		end
	end
	if st.fadeFrom then
		local k = (now - st.fadeAt) / st.fadeLen
		if k < 1 then
			local from = {}
			for bone, cf in pairs(st.fadeFrom) do
				from[bone] = cf
			end
			pose = Ogre.mix(from, pose, smooth(k))
		else
			st.fadeFrom = nil
		end
	end
	st.shown = pose
	local top = {}
	for bone, cf in pairs(pose) do
		top[bone] = cf
	end
	local g = giggle(st, name, now)
	if g < Ogre.length("Giggle") then
		Ogre.add(top, Ogre.clip("Giggle", g, FLESH), 1)
	end
	local hurt = srv - (attr(st.model, "HurtAt") or 0)
	if hurt >= 0 and hurt < Ogre.length("Hurt") and name ~= "Death" then
		Ogre.add(top, Ogre.clip("Hurt", hurt, FLESH), 0.8)
	end

	if not st.soles then
		buildSoles(st)
	end
	readGround(st, now, far)
	groundBase(st, dt)
	local body = CFrame.new(0, st.lift, 0) * top.Body
	local bend = Punch.bend(st.model, st.view, st.hip + st.size.Y / 2, now)
	if bend then
		body = bend * body
	end
	body = st.root.CFrame:ToObjectSpace(st.view).Rotation * body
	st.joints.Body.Transform = body
	if st.bones then
		Ogre.bend(st.bones, top)
	else -- модель ещё едет: двигаются хотя бы детали
		for name, j in pairs(st.joints) do
			if name ~= "Body" then
				j.Transform = Ogre.place(top, name).Rotation
			end
		end
	end
	moveCane(st, top, body, srv)
	carryHero(st, top, body)
end

-- Стопа встала: под великаном вздрагивает земля, из-под лапы бегущего зверя летит пыль. Только рядом с камерой
local PAW_FAR, STOMP_FAR = 45, 80
local function watchSteps(st)
	st.onStep = function(a, b, c)
		local cam = workspace.CurrentCamera
		local at, power = a, b
		if not st.giant then -- BeastPose зовёт с именем лапы
			at, power = b, c
		end
		local far = cam and (cam.CFrame.Position - at).Magnitude or math.huge
		if not st.grounded or far > (st.giant and STOMP_FAR or PAW_FAR) then
			return
		end
		if st.giant then
			st.model:SetAttribute("Footfall", os.clock()) -- звук и дрожь камеры на Арене — в TrialBoss
			CreepShow.stomp(at, 0.45 * power, st.floorY)
		elseif power > 0.3 then
			CreepShow.paw(st.floorY and Vector3.new(at.X, st.floorY, at.Z) or CreepShow.ground(at), -st.view.LookVector, st.scale, false, st.floorY ~= nil)
		end
	end
end

-- Новый замах или удар: зовём постановку (CreepShow) один раз на каждый
local SHOW_FAR = 90
local function showAttack(st, srv, near)
	local m = st.model
	local wAt, sAt = attr(m, "WindupAt"), attr(m, "StrikeAt")
	local newWindup, newStrike = wAt and wAt ~= st.seenWindup, sAt and sAt ~= st.seenStrike
	st.seenWindup, st.seenStrike = wAt or st.seenWindup, sAt or st.seenStrike
	local dash = st.boar and attr(m, "DashUntil") or 0
	if (not near or not (newWindup or newStrike)) and (dash == 0 or st.gored == dash or srv < dash + Beast.GORE_AT) then
		return
	end
	local kind = st.golem and "golem" or st.ogre and "ogre" or st.giant and "troll" or st.boar and "boar" or "wolf"
	local c = { kind = kind, s = st.scale, floor = st.floorY, move = m:GetAttribute("Move"), cf = function()
		return st.view
	end }
	if near and newWindup and srv - wAt < 0.3 then
		c.len = attr(m, "WindupLen") or 1
		c.alive = function() -- сбитый замах гасит камни
			return m.Parent ~= nil and (m:GetAttribute("WindupAt") == wAt or (attr(m, "StrikeAt") or 0) > wAt)
		end
		c.digs = kind == "boar" and c.move == "charge" and Beast.DIG_AT or nil
		c.at = not st.floorY and function() -- поле может прийти позже замаха
			return m:GetAttribute("ThrowAt")
		end or nil
		c.hold = st.forest and function()
			return Forest.hold(st)
		end or nil
		CreepShow.windup(c)
	end
	if st.gored ~= dash and dash > 0 and srv >= dash + Beast.GORE_AT then -- кабан добежал и поддевает клыками
		st.gored = dash
		if srv - dash < 0.3 and near then
			c.move = "melee"
			CreepShow.strike(c)
		end
	end
	if near and newStrike and srv - sAt < 0.3 then
		st.strikes = (st.strikes or 0) + 1
		c.n = st.attacks or st.strikes -- у волка серпы идут за той лапой, которой он бьёт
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
				if st.fallAt then -- лежит на боку: тело у самой земли, а не там, где был корень
					at = (st.view * CFrame.new(0, -1.3 * st.scale, 0)).Position
				end
				Punch.pop(model, at, max(size.X, size.Y, size.Z) / 2, st.colors)
			else
				Punch.hide(model)
			end
			continue
		end
		local wait = interval(st.root.Position, camCf, tanX, tanY, view, full)
		if not st.view then
			face(st, srv, 0)
		end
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
			st.dashing = not st.giant and Beast.dashing(st, srv)
			if not st.onStep then
				watchSteps(st)
			end
			if not st.fallAt then -- мёртвый волк падает там, где стоял
				face(st, srv, dt)
				if st.ogre then
					st.gait = nil -- шаги — в клипах
				elseif st.giant then
					Giant.move(st, st.view, dt)
				else
					Beast.move(st, st.view, dt)
				end
			end

			findBones(st, now)
			if st.ogre then
				poseOgre(st, now, srv, dt, wait > 0)
				continue
			end
			resetTargets()
			local dead = poseDeath(st, srv)
			if st.forest then
				if dead then
					Forest.die(st, srv - attr(st.model, "DieAt"))
				else
					poseForest(st, now, srv, dt)
				end
			elseif not dead then
				if st.giant then
					poseGiant(st, now, srv, dt)
				elseif st.fallAt then
					Beast.die(st, srv - st.fallAt, want)
				else
					poseBeast(st, now, srv, dt)
				end
				poseHurt(st, srv)
			end
			apply(st, now, dt, dead, wait > 0)
		end
	end
end

-- Арена гладиаторов: существа лежат внутри арен, поэтому находим их по метке (TrialBosses.TAG)
CollectionService:GetInstanceAddedSignal("TrialCreep"):Connect(track)
CollectionService:GetInstanceRemovedSignal("TrialCreep"):Connect(untrack)
for _, m in ipairs(CollectionService:GetTagged("TrialCreep")) do
	task.spawn(track, m)
end

local function watch(f)
	for _, m in ipairs(f:GetChildren()) do
		task.spawn(track, m)
	end
	f.ChildAdded:Connect(function(m)
		task.spawn(track, m)
	end)
	f.ChildRemoved:Connect(untrack)
end
-- Папку кэмпов не ждём: она может приехать поздно, а Арена должна жить и без неё. Следим и за заменой
local folder = nil
local function onFolder(c)
	if c.Name == "Creeps" and c:IsA("Folder") and c ~= folder then
		folder = c
		watch(c)
	end
end
workspace.ChildAdded:Connect(onFolder)
local ready = workspace:FindFirstChild("Creeps")
if ready then
	onFolder(ready)
end

RunService.PreSimulation:Connect(step)
