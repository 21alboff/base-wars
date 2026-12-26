-- LocalScript "GoblinLife" -> StarterPlayerScripts
-- Оживляет гоблина в лавке (workspace.HeroAltars.Goblin<сторона>, строит Server.Heroes.buildGoblin).
-- Только картинка на клиенте: сервер ставит детали неподвижно, здесь они двигаются каждый кадр.
--   ждёт: дышит, оглядывается, шевелит ушами, потирает руки, пересчитывает монету;
--   герой подошёл: машет ему и следит за ним головой; ушёл — машет вслед;
--   покупка (атрибут SaleAt у модели, ставит сервер): подпрыгивает, вскидывает руки, подбрасывает монету;
--   отказ (атрибут RefuseAt): качает головой.
-- Так же живёт ростовщик в кассе на площади лобби (workspace.LobbyCastle.GoblinBank, ставит LobbyServer). Пока рядом
-- никого, он при деле: перебирает монеты на прилавке, подбрасывает одну и следит за ней. Моргает и шевелит челюстью,
-- если у модели есть кости RightLid, LeftLid и Jaw. SaleAt и RefuseAt ему ставит окно лавки (LobbyShopUI) у себя.
-- Движения крупные и не быстрые: на слабом компьютере (6–9 кадров в секунду) мелкое не видно.
--
-- Какие детали двигаются (имена как у модели из деталей): Body, Head, EarL, EarR, Nose, ArmL, ArmR, Relic.
-- HD-продавец (Goblin_Merchant со своим скелетом) лежит в модели лавки как «Seller», его ставит сервер:
-- тело целиком покачивается и подпрыгивает, голова, уши и руки двигаются костями (poseBones).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local sin, abs, max, clamp = math.sin, math.abs, math.max, math.clamp

local NEAR = 16 -- герой ближе — гоблин его замечает
local VIEW = 140 -- дальше от камеры не анимируем

-- Опорные точки в осях лавки (перед лавки -Z, прилавок перед гоблином). Для модели из деталей они точные,
-- для HD-продавца вычисляются по его габариту.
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

-- 0 → 1 → 0 с ровной серединой: плавно вошёл в занятие к a + e, вышел к b
local function hold(t, a, b, e)
	return smooth((t - a) / e) * smooth((b - t) / e)
end

-- Руки ростовщика. palm — от локтя до пальцев левой руки, когда руки опущены. Позы, градусы: плечо вперёд, плечо вбок,
-- предплечье вперёд, предплечье вбок. У модели из Tripo (Folk_Banker) плечи выше, а руки длиннее: углы другие, а кисти
-- приходят в те же точки над прилавком.
local HANDS = {
	Goblin_Banker = {
		palm = Vector3.new(-0.2, -2.05, -0.75),
		left = { rest = { 40, 17, 35, 15 }, take = { 66, 16, 11, 1 }, lift = { 73, 8, 29, 3 }, place = { 73, -1, 14, -3 } },
		right = { rest = { 40, -17, 35, -15 }, toss = { 48, 4, 52, 0 } },
	},
	Folk_Banker = {
		palm = Vector3.new(-0.45, -2.69, -0.38),
		left = { rest = { 48, 18, 0, 14 }, take = { 51, 17, 0, 7 }, lift = { 24, 11, 58, 14 }, place = { 51, 7, 0, 2 } },
		right = { rest = { 43, -18, 6, -14 }, toss = { 12, -5, 63, -7 } },
	},
}

local shops = {} -- [модель] = состояние

local function frameOf(model)
	-- осями лавки служит прилавок (Counter) или опорная деталь модели
	local counter = model:FindFirstChild("Counter", true)
	if counter and counter:IsA("BasePart") then
		return counter.CFrame * CFrame.new(0, -counter.Size.Y / 2, counter.Size.Z * 0.75)
	end
	return model:GetPivot()
end

local function track(model)
	local seller = model:FindFirstChild("Seller")
	local root = seller or model
	local frame = frameOf(model)
	local st = { model = model, frame = frame, parts = {}, others = {}, seed = (#model.Name * 7.3) % 10,
		banker = model.Name == "GoblinBank", steward = model.Name == "QuestGoblin" }
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("BasePart") and d.Name ~= "Counter" and d.Name ~= "Cloth" then
			local entry = { part = d, base = frame:ToObjectSpace(d.CFrame) }
			if d.Name == "Body" or d.Name == "Head" or d.Name == "EarL" or d.Name == "EarR" or d.Name == "Nose"
				or d.Name == "ArmL" or d.Name == "ArmR" or d.Name == "Relic" or d.Name == "Potion" then
				st.parts[d.Name] = entry
			elseif seller then
				table.insert(st.others, entry) -- прочие детали HD-продавца двигаются вместе с телом
			end
		end
	end
	-- кости HD-продавца (скелет из tools/hdcloud/goblin-rig.json): поворот покоя в осях лавки
	if seller then
		for _, d in ipairs(seller:GetDescendants()) do
			if d:IsA("Bone") then
				st.bones = st.bones or {}
				local cf = frame:ToObjectSpace(d.WorldCFrame)
				st.bones[d.Name] = { bone = d, rest = cf.Rotation, at = cf }
			end
		end
	end
	-- опоры: низ тела, шея, плечи, корни ушей
	local body = st.parts.Body
	if body then
		local p, sz = body.base.Position, body.part.Size
		st.hip = Vector3.new(p.X, p.Y - sz.Y / 2, p.Z)
		st.neck = Vector3.new(p.X, p.Y + sz.Y / 2, p.Z)
	elseif seller and seller:FindFirstChildWhichIsA("BasePart", true) then
		local cf, size = seller:GetBoundingBox()
		local p = frame:PointToObjectSpace(cf.Position)
		st.hip = Vector3.new(p.X, p.Y - size.Y / 2, p.Z)
		st.neck = Vector3.new(p.X, p.Y + size.Y * 0.3, p.Z)
	else
		return nil
	end
	for _, arm in ipairs({ "ArmL", "ArmR" }) do
		local a = st.parts[arm]
		if a then
			local p = a.base.Position
			st[arm .. "Pivot"] = Vector3.new(p.X, p.Y + a.part.Size.Y / 2 - 0.15, p.Z)
		end
	end
	st.side = model:GetAttribute("Side")
	-- монета в руке ростовщика: точка у пальцев в осях кости предплечья
	st.hands = HANDS[seller and seller:GetAttribute("HDName")] or HANDS.Goblin_Banker
	local fore = st.banker and st.bones and st.bones.LeftForeArm
	local coin = model:FindFirstChild("Prop_BankCoin")
	if fore and coin then
		st.palm = fore.at:PointToObjectSpace(fore.at.Position + st.hands.palm)
		st.coin = coin
	end
	return st
end

-- поворот rot вокруг точки pivot (в осях лавки)
local function around(pivot, rot)
	return CFrame.new(pivot) * rot * CFrame.new(-pivot)
end

local function nearestHero(st)
	local best, bestD = nil, NEAR
	local origin = st.frame.Position
	for _, plr in ipairs(Players:GetPlayers()) do
		local ch = plr.Character
		local r = ch and ch:FindFirstChild("HumanoidRootPart")
		if r and abs(r.Position.Y - origin.Y) < 12 then
			local d = (Vector3.new(r.Position.X, origin.Y, r.Position.Z) - origin).Magnitude
			if d < bestD then
				best, bestD = r, d
			end
		end
	end
	return best
end

-- монета: взлетает из руки, крутится и падает обратно (только у себя на экране)
local coins = {}
local function tossCoin(st, from, scale)
	scale = scale or 1
	local p = Instance.new("Part")
	p.Name = "GoblinCoin"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Shape = Enum.PartType.Cylinder
	p.Size = Vector3.new(0.15, 0.6, 0.6) * scale
	p.Color = Color3.fromRGB(255, 205, 60)
	p.Material = Enum.Material.Neon
	p.Parent = st.model
	table.insert(coins, { part = p, from = from, t = 0 })
end

local function updateCoins(dt)
	for i = #coins, 1, -1 do
		local c = coins[i]
		c.t += dt
		local k = c.t / 0.9
		if k >= 1 or not c.part.Parent then
			c.part:Destroy()
			table.remove(coins, i)
		else
			local h = 4 * k * (1 - k) * 3.5
			c.part.CFrame = CFrame.new(c.from + Vector3.new(0, h, 0)) * CFrame.Angles(c.t * 14, 0, math.rad(90))
		end
	end
end

-- HD-продавец: те же движения через кости. Повороты в осях лавки (перед -Z, правая рука +X); кость
-- поворачивается вокруг своего начала: Transform = R⁻¹ · Q · R (R — поворот кости в покое в осях лавки).
-- Руки не поднимаются выше плеча: рукав и плащ у модели слиты с рукой и при сильном взмахе тянутся.
-- Поза меняется не рывком, а догоняет нужную (st.follow — доля пути за кадр)
local function setBone(st, name, q)
	local b = st.bones[name]
	if b then
		b.q = b.q and b.q:Lerp(q, st.follow) or q
		b.bone.Transform = b.rest:Inverse() * b.q * b.rest
	end
end

-- Занятие ростовщика, пока он один: CYCLE секунд по кругу. Возвращает силу «считает монеты» и «подбрасывает монету»
local CYCLE, TOSS = 11, 7.4
local function chores(t)
	local at = t % CYCLE
	return hold(at, 0, 6.2, 0.6), hold(at, 6.6, 9, 0.5)
end

local function mix(a, b, k)
	return { a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k, a[4] + (b[4] - a[4]) * k }
end
local function setArm(st, side, pose)
	setBone(st, side .. "Arm", CFrame.Angles(math.rad(pose[1]), 0, math.rad(pose[2])))
	setBone(st, side .. "ForeArm", CFrame.Angles(math.rad(pose[3]), 0, math.rad(pose[4])))
end

-- Точка над правой ладонью: отсюда взлетает монета
local function handOf(st)
	local fore = st.bones and st.bones.RightForeArm
	if fore then
		local palm = st.hands.palm
		local rest = fore.at:PointToObjectSpace(fore.at.Position + Vector3.new(-palm.X, palm.Y, palm.Z))
		return fore.bone.TransformedWorldCFrame * rest + Vector3.new(0, 0.4, 0)
	end
	return st.frame * Vector3.new(1.2, 5, -1)
end

local COIN = 2.2 -- секунд на одну монету: взял из кучки, поднял, положил на столбик, вернулся
local function poseBanker(st, now, t, joy, sinceSale, wave, hero)
	local LEFT, RIGHT = st.hands.left, st.hands.right
	local left, right = LEFT.rest, RIGHT.rest
	local carry = false
	if joy > 0 then
		local shake = sin(sinceSale * 12) * 14
		right = mix(right, { 70, 28, 110 + shake, 8 }, joy)
		left = mix(left, { 70, -28, 110 - shake, -8 }, joy)
	elseif wave > 0 then
		right = mix(right, { 70, 28, 110, 8 + sin(now * 9) * 20 }, smooth(wave * 2))
	elseif hero then
		-- покупатель у окна: обе руки на прилавке, пальцы нетерпеливо постукивают, левая иногда приглашает
		local tap = max(0, sin(now * 8)) * 5
		right = { right[1], right[2], right[3] + tap, right[4] }
		left = mix(left, LEFT.lift, bump(t % 6, 1, 3.4))
	else
		local count, toss = chores(t)
		local c = (t % CYCLE) % COIN / COIN
		local pose
		if c < 0.2 then
			pose = LEFT.take
		elseif c < 0.45 then
			pose = mix(LEFT.take, LEFT.lift, smooth((c - 0.2) / 0.2))
		elseif c < 0.7 then
			pose = mix(LEFT.lift, LEFT.place, smooth((c - 0.45) / 0.2))
		else
			pose = mix(LEFT.place, LEFT.take, smooth((c - 0.7) / 0.25))
		end
		carry = count > 0.9 and c > 0.18 and c < 0.72
		left = mix(left, pose, count)
		right = mix(right, RIGHT.toss, toss)
		right[3] += bump(t % CYCLE, TOSS - 0.25, TOSS + 0.2) * 22
	end
	setArm(st, "Left", left)
	setArm(st, "Right", right)
	-- монета видна, только пока он её несёт
	local fore = st.coin and st.bones.LeftForeArm
	if fore then
		local at = fore.bone.TransformedWorldCFrame * st.palm
		for _, d in ipairs(st.coin:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Transparency = carry and 0 or 1
				d.CastShadow = false
				d.CFrame = CFrame.new(at) * st.frame.Rotation * CFrame.Angles(0, math.rad(50), 0)
			end
		end
	end
end

-- Управляющий с заданием (QuestGoblin): в левой руке свиток, правой зовёт и машет. Пока один — сверяется со свитком
local SCROLL, HANG = { 25, 4, 62, 18 }, { 12, 12, 18, 0 }
local function reading(t)
	return hold(t % 10, 5, 8.5, 0.5)
end
local function poseSteward(st, now, t, joy, sinceSale, wave, hero)
	local left, right = SCROLL, HANG
	if joy > 0 then
		right = mix(HANG, { 70, 28, 110 + sin(sinceSale * 12) * 14, 10 }, joy)
		left = mix(SCROLL, { 55, 4, 75, 10 }, joy)
	elseif wave > 0 then
		right = mix(HANG, { 70, 28, 100, 10 + sin(now * 9) * 20 }, smooth(wave * 2))
	elseif hero then
		-- рассказывает: ладонь то открывается к игроку, то опускается
		right = mix(HANG, { 38, 16, 52, 6 }, 0.5 + 0.5 * sin(t * 1.6))
	else
		left = mix(SCROLL, { 42, 10, 66, 24 }, reading(t))
	end
	setArm(st, "Left", left)
	setArm(st, "Right", right)
end

local LID, JAW = math.rad(-88), math.rad(-15) -- веко закрыто, рот открыт
local function poseFace(st, t, joy, sinceSale, wave)
	local shut = max(bump(t % 3.7, 0, 0.26), bump((t + 1) % 8.3, 0, 0.24), joy * 0.3, 0.08) -- от радости щурится
	for _, name in ipairs({ "RightLid", "LeftLid" }) do
		local b = st.bones[name]
		if b then
			b.q = nil -- моргание быстрое, без сглаживания
			setBone(st, name, CFrame.Angles(LID * shut, 0, 0))
		end
	end
	local talk = max(wave * abs(sin(t * 8)), joy * (0.6 + 0.4 * abs(sin(sinceSale * 9))))
	setBone(st, "Jaw", CFrame.Angles(JAW * talk, 0, 0))
end

local function poseBones(st, now, t, joy, sinceSale, wave, hero, headRot, perk, twitch)
	local A = CFrame.Angles
	setBone(st, "Head", headRot)
	setBone(st, "RightEar", A(0, 0, perk + bump((t + 1.3) % 4.1, 0, 0.25) * 0.5))
	setBone(st, "LeftEar", A(0, 0, -(perk + twitch)))
	poseFace(st, t, joy, sinceSale, wave)
	if st.banker and st.bones.Jaw then
		poseBanker(st, now, t, joy, sinceSale, wave, hero)
		return
	end
	if st.steward and st.bones.Jaw then
		poseSteward(st, now, t, joy, sinceSale, wave, hero)
		return
	end
	local rArm, lArm, rFore, lFore
	if joy > 0 then
		local f = 1.4 + math.sin(sinceSale * 12) * 0.3
		rArm, lArm = A(0.6 * joy, 0, 0.25 * joy), A(0.6 * joy, 0, -0.25 * joy)
		rFore, lFore = A(f * joy, 0, 0), A(f * joy, 0, 0)
	elseif wave > 0 then
		local w = smooth(wave * 2)
		rArm, lArm = A(0.5 * w, 0, 0.4 * w), A(0.3 * wave, 0, 0)
		rFore, lFore = A(1.5 * w, 0, (0.3 + math.sin(now * 9) * 0.45) * w), CFrame.identity
	elseif hero then
		local rub = math.sin(now * 7) * 0.2
		rArm, lArm = A(0.9, 0, -0.45 + rub), A(0.9, 0, 0.45 + rub)
		rFore, lFore = A(0.5, 0, 0), A(0.5, 0, 0)
	else
		local count = bump(t % 9, 6, 8.5)
		rArm, lArm = A(math.sin(t * 1.1 + 1) * 0.1 + 0.5 * count, 0, -0.2 * count), A(math.sin(t * 1.1) * 0.1, 0, 0)
		rFore, lFore = A(1.3 * count, 0, 0), CFrame.identity
	end
	setBone(st, "RightArm", rArm)
	setBone(st, "LeftArm", lArm)
	setBone(st, "RightForeArm", rFore)
	setBone(st, "LeftForeArm", lFore)
end

local function animate(st, now, dt)
	local frame = st.frame
	local seed = st.seed
	local t = now + seed
	st.follow = 1 - math.exp(-14 * dt)

	-- кто рядом: здороваемся с подошедшим, машем вслед ушедшему
	local hero = nearestHero(st)
	if hero and not st.hero then
		st.greetT = now
	elseif not hero and st.hero then
		st.byeT = now
	end
	st.hero = hero

	local sale = st.model:GetAttribute("SaleAt")
	local sinceSale = sale and (workspace:GetServerTimeNow() - sale) or 99
	if sale and sale ~= st.lastSale then
		st.lastSale = sale
		local a = st.parts.ArmR
		if sinceSale < 1 and st.banker then
			tossCoin(st, handOf(st), 1.4)
		elseif sinceSale < 1 and a then
			tossCoin(st, (frame * a.base * CFrame.new(0, -a.part.Size.Y / 2, -0.3)).Position)
		end
	end

	-- тело: дыхание и покачивание с ноги на ногу; при покупке — прыжок
	local joy = sinceSale < 1.6 and bump(sinceSale, 0, 1.6) or 0
	local hop = sinceSale < 1.6 and abs(sin(sinceSale * 7)) * (1 - sinceSale / 1.6) or 0
	local calm = st.banker and 0.35 or 1 -- у ростовщика руки на прилавке: качается слабее
	local bodyRot = CFrame.Angles(sin(t * 1.3) * 0.04 * calm, 0, sin(t * 0.9) * 0.12 * calm)
	local bodyMove = CFrame.new(sin(t * 0.9) * 0.15 * calm, abs(sin(t * 1.8)) * 0.08 + hop * (st.banker and 0.8 or 1.4), 0)

	-- голова: оглядывается сама или следит за героем
	local yaw, pitch = 0, 0
	if hero then
		local dir = frame:VectorToObjectSpace(hero.Position - frame:PointToWorldSpace(st.neck))
		yaw = clamp(math.atan2(-dir.X, -dir.Z), -1.1, 1.1)
		pitch = -0.1
	else
		-- взгляд по сторонам рывками: держит направление, потом переводит
		local slot = math.floor(t / 2.6)
		local target = (((slot * 7919) % 5) - 2) * 0.35
		local prevT = ((((slot - 1) * 7919) % 5) - 2) * 0.35
		yaw = prevT + (target - prevT) * smooth((t % 2.6) / 0.35)
		pitch = -0.15 * bump(t % 7, 4.5, 6.5) -- иногда опускает глаза на товар
		if st.steward then
			local read = reading(t) -- смотрит в свиток
			yaw, pitch = yaw * (1 - read) + 0.4 * read, pitch * (1 - read) - 0.3 * read
		elseif st.banker then
			-- считает — смотрит на монеты, подбросил — следит за полётом
			local count, toss = chores(t)
			local flight = bump(t % CYCLE, TOSS, TOSS + 0.9)
			yaw = yaw * (1 - max(count, toss)) + (0.35 + sin(t * 2.8) * 0.08) * count - 0.25 * toss
			pitch = -0.23 * count + (-0.1 + 0.45 * flight) * toss
			local turn = math.floor(t / CYCLE)
			if t % CYCLE > TOSS and st.tossed ~= turn then
				st.tossed = turn
				if t % CYCLE < TOSS + 0.3 then
					tossCoin(st, handOf(st), 1.4)
				end
			end
		end
	end
	st.yaw = st.yaw and (st.yaw + (yaw - st.yaw) * 0.25) or yaw
	-- отказ (не хватает кусков, уже куплено): качает головой
	local refuse = st.model:GetAttribute("RefuseAt")
	local sinceRefuse = refuse and (workspace:GetServerTimeNow() - refuse) or 99
	local shake = sinceRefuse < 1 and sin(sinceRefuse * 16) * 0.45 * (1 - sinceRefuse) or 0
	local headRot = CFrame.Angles(pitch + joy * 0.35, st.yaw + shake, sin(t * 0.7) * 0.06)

	-- руки
	local armL, armR = CFrame.identity, CFrame.identity
	local greet = st.greetT and (now - st.greetT) or 99
	local bye = st.byeT and (now - st.byeT) or 99
	local wave = max(greet < 1.8 and bump(greet, 0, 1.8) or 0, bye < 1.2 and bump(bye, 0, 1.2) or 0)
	if joy > 0 then
		-- обе руки вверх от радости
		armL = CFrame.Angles(0, 0, -2.5 * joy + sin(sinceSale * 12) * 0.3 * joy)
		armR = CFrame.Angles(0, 0, 2.5 * joy - sin(sinceSale * 12) * 0.3 * joy)
	elseif wave > 0 then
		-- правой машет, левой упирается в прилавок
		armR = CFrame.Angles(-0.3 * wave, 0, (2.4 + sin(now * 9) * 0.45) * smooth(wave * 2))
		armL = CFrame.Angles(0.4 * wave, 0, 0)
	elseif hero then
		-- герой у прилавка: потирает ладони
		local rub = sin(now * 7) * 0.25
		armL = CFrame.Angles(0.9, 0, 0.45 + rub)
		armR = CFrame.Angles(0.9, 0, -0.45 + rub)
	else
		-- ждёт: руки покачиваются, иногда пересчитывает монету (правую к лицу)
		local count = bump(t % 9, 6, 8.5)
		armL = CFrame.Angles(sin(t * 1.1) * 0.12, 0, -0.1)
		armR = CFrame.Angles(sin(t * 1.1 + 1) * 0.12 + 1.6 * count, 0, 0.1 - 0.5 * count)
	end

	-- уши: подёргиваются, при виде героя встают торчком
	local perk = (hero and 0.35 or 0) + joy * 0.4
	local twitch = bump(t % 3.7, 0, 0.25) * 0.5
	local earL = CFrame.Angles(0, 0, -(perk + twitch))
	local earR = CFrame.Angles(0, 0, perk + bump((t + 1.3) % 4.1, 0, 0.25) * 0.5)

	local body = CFrame.new(st.hip) * bodyMove * bodyRot * CFrame.new(-st.hip)
	local head = body * around(st.neck, headRot)
	local function put(name, cf)
		local e = st.parts[name]
		if e then
			e.part.CFrame = frame * cf * e.base
		end
	end
	put("Body", body)
	for _, e in ipairs(st.others) do
		e.part.CFrame = frame * ((st.parts.Body or st.bones) and body or head) * e.base
	end
	put("Head", head)
	put("Nose", head)
	if st.parts.EarL then
		local p = st.parts.EarL.base.Position
		put("EarL", head * around(p + Vector3.new(0.5, 0, 0), earL))
	end
	if st.parts.EarR then
		local p = st.parts.EarR.base.Position
		put("EarR", head * around(p - Vector3.new(0.5, 0, 0), earR))
	end
	if st.ArmLPivot then
		put("ArmL", body * around(st.ArmLPivot, armL))
	end
	if st.ArmRPivot then
		put("ArmR", body * around(st.ArmRPivot, armR))
	end
	if st.bones then
		poseBones(st, now, t, joy, sinceSale, wave, hero, headRot, perk, twitch)
	end
	-- товар на прилавке: реликвия медленно вращается и парит, при покупке — быстрее
	local relic = st.parts.Relic
	if relic then
		relic.part.CFrame = frame * CFrame.new(0, sin(t * 1.5) * 0.15 + joy * 0.6, 0) * relic.base
			* CFrame.Angles(0, t * (1 + joy * 6), 0)
	end
end

-- кто на виду: лавки героев на карте и касса на площади лобби (когда её модель со скелетом уже пришла)
local function each(visit)
	local altars = workspace:FindFirstChild("HeroAltars")
	for _, m in ipairs(altars and altars:GetChildren() or {}) do
		if m:IsA("Model") and string.sub(m.Name, 1, 6) == "Goblin" then
			visit(m)
		end
	end
	local castle = workspace:FindFirstChild("LobbyCastle")
	for _, name in ipairs({ "GoblinBank", "QuestGoblin" }) do -- ростовщик и управляющий замками
		local shop = castle and castle:FindFirstChild(name)
		local seller = shop and shop:FindFirstChild("Seller")
		if seller and (shops[shop] or seller:FindFirstChildWhichIsA("Bone", true)) then
			visit(shop)
		end
	end
	local bases = workspace:FindFirstChild("HomeBases") -- управляющий на пристани своего замка
	for _, base in ipairs(bases and bases:GetChildren() or {}) do
		local shop = base:FindFirstChild("QuestGoblin")
		local seller = shop and shop:FindFirstChild("Seller")
		if seller and (shops[shop] or seller:FindFirstChildWhichIsA("Bone", true)) then
			visit(shop)
		end
	end
end

-- Модель приходит игроку по частям: лавка раньше продавца, продавец раньше костей. Берём её, когда за секунду ничего
-- нового не пришло, а если тела ещё нет, смотрим снова через секунду (отчёт dot 269: гоблин стоял весь матч)
local RETRY = 1
local waiting = {} -- [модель] = { деталей было, когда смотреть снова }
local function forget(model, st)
	st.added:Disconnect()
	shops[model] = nil
end
local function awake(model, now)
	local w = waiting[model]
	if w and now < w[2] then
		return nil
	end
	local count = #model:GetDescendants()
	if not w or w[1] ~= count then
		waiting[model] = { count, now + RETRY }
		return nil
	end
	local st = track(model)
	if st then
		-- деталь или кость пришла ещё позже (голова после тела): ставим всё в покой и собираем заново
		st.added = model.DescendantAdded:Connect(function(d)
			if d.Name ~= "GoblinCoin" and (d:IsA("BasePart") or d:IsA("Bone")) and shops[model] == st then
				forget(model, st)
				for _, e in pairs(st.parts) do
					e.part.CFrame = st.frame * e.base
				end
				for _, e in ipairs(st.others) do
					e.part.CFrame = st.frame * e.base
				end
				for _, b in pairs(st.bones or {}) do
					b.bone.Transform = CFrame.identity
				end
			end
		end)
	end
	waiting[model] = st == nil and { count, now + RETRY } or nil
	return st
end

RunService.RenderStepped:Connect(function(dt)
	updateCoins(dt)
	local cam = workspace.CurrentCamera
	local camPos = cam and cam.CFrame.Position
	local now = os.clock()
	each(function(m)
		local st = shops[m] or awake(m, now)
		shops[m] = st
		if st and camPos and (st.frame.Position - camPos).Magnitude < VIEW then
			animate(st, now, dt)
		end
	end)
	for m, st in pairs(shops) do
		if not m.Parent then
			forget(m, st)
		end
	end
	for m in pairs(waiting) do
		if not m.Parent then
			waiting[m] = nil
		end
	end
end)
