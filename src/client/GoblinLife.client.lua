-- LocalScript "GoblinLife" -> StarterPlayerScripts
-- Оживляет гоблина в лавке (workspace.HeroAltars.Goblin<сторона>, строит Server.Heroes.buildGoblin).
-- Только картинка на клиенте: сервер ставит детали неподвижно, здесь они двигаются каждый кадр.
--   ждёт: дышит, оглядывается, шевелит ушами, потирает руки, пересчитывает монету;
--   герой подошёл: машет ему и следит за ним головой; ушёл — машет вслед;
--   покупка (атрибут SaleAt у модели, ставит сервер): подпрыгивает, вскидывает руки, подбрасывает монету;
--   отказ (атрибут RefuseAt): качает головой.
-- Так же живёт ростовщик в кассе на площади лобби (workspace.LobbyCastle.GoblinBank, ставит LobbyServer). Пока рядом
-- никого, он при деле: перебирает монеты на прилавке, подбрасывает одну и следит за ней. Моргает и шевелит челюстью,
-- если у модели есть кости RightLid, LeftLid и Jaw. SaleAt и RefuseAt ему ставит окно лавки (CollectionUI) у себя.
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
		banker = model.Name == "GoblinBank" }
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
				st.bones[d.Name] = { bone = d, rest = (frame:Inverse() * d.WorldCFrame).Rotation }
			end
		end
	end
	-- опоры: низ тела, шея, плечи, корни ушей
	local body = st.parts.Body
	if body then
		local p, sz = body.base.Position, body.part.Size
		st.hip = Vector3.new(p.X, p.Y - sz.Y / 2, p.Z)
		st.neck = Vector3.new(p.X, p.Y + sz.Y / 2, p.Z)
	elseif seller then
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

local LID = math.rad(-70) -- веко опускается поворотом вперёд и вниз
local function poseFace(st, t, joy, sinceSale, wave)
	local shut = max(bump(t % 3.7, 0, 0.22), bump((t + 1) % 8.3, 0, 0.2), joy * 0.5) -- от радости щурится
	setBone(st, "RightLid", CFrame.Angles(LID * shut, 0, 0))
	setBone(st, "LeftLid", CFrame.Angles(LID * shut, 0, 0))
	local talk = max(wave * abs(sin(t * 8)), joy * (0.6 + 0.4 * abs(sin(sinceSale * 9))))
	setBone(st, "Jaw", CFrame.Angles(-0.35 * talk, 0, 0))
end

local function poseBones(st, now, t, joy, sinceSale, wave, hero, headRot, perk, twitch)
	local A = CFrame.Angles
	setBone(st, "Head", headRot)
	setBone(st, "RightEar", A(0, 0, perk + bump((t + 1.3) % 4.1, 0, 0.25) * 0.5))
	setBone(st, "LeftEar", A(0, 0, -(perk + twitch)))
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
	elseif st.banker then
		-- перекладывает монеты из стопки в стопку: руки по очереди тянутся к прилавку; потом подбрасывает одну
		local count, toss = chores(t)
		local r, l = max(0, sin(t * 4)), max(0, -sin(t * 4))
		rArm = A((0.5 + 0.35 * r) * count + 0.35 * toss, 0, (-0.3 + 0.3 * r) * count)
		lArm = A((0.5 + 0.35 * l) * count, 0, (0.3 - 0.3 * l) * count)
		local flick = bump(t % CYCLE, TOSS - 0.3, TOSS + 0.2) * 0.5
		rFore, lFore = A((0.75 - 0.3 * r) * count + (1 + flick) * toss, 0, 0), A((0.75 - 0.3 * l) * count, 0, 0)
	else
		local count = bump(t % 9, 6, 8.5)
		rArm, lArm = A(math.sin(t * 1.1 + 1) * 0.1 + 0.5 * count, 0, -0.2 * count), A(math.sin(t * 1.1) * 0.1, 0, 0)
		rFore, lFore = A(1.3 * count, 0, 0), CFrame.identity
	end
	setBone(st, "RightArm", rArm)
	setBone(st, "LeftArm", lArm)
	setBone(st, "RightForeArm", rFore)
	setBone(st, "LeftForeArm", lFore)
	poseFace(st, t, joy, sinceSale, wave)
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
			tossCoin(st, frame * Vector3.new(1.2, 5, -1), 1.4)
		elseif sinceSale < 1 and a then
			tossCoin(st, (frame * a.base * CFrame.new(0, -a.part.Size.Y / 2, -0.3)).Position)
		end
	end

	-- тело: дыхание и покачивание с ноги на ногу; при покупке — прыжок
	local joy = sinceSale < 1.6 and bump(sinceSale, 0, 1.6) or 0
	local hop = sinceSale < 1.6 and abs(sin(sinceSale * 7)) * (1 - sinceSale / 1.6) or 0
	local bodyRot = CFrame.Angles(sin(t * 1.3) * 0.04, 0, sin(t * 0.9) * 0.12)
	local bodyMove = CFrame.new(sin(t * 0.9) * 0.15, abs(sin(t * 1.8)) * 0.08 + hop * 1.4, 0)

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
		if st.banker then
			-- считает — смотрит на монеты, подбросил — следит за полётом
			local count, toss = chores(t)
			local flight = bump(t % CYCLE, TOSS, TOSS + 0.9)
			yaw = yaw * (1 - max(count, toss)) + sin(t * 2) * 0.12 * count - 0.25 * toss
			pitch = -0.32 * count + (-0.1 + 0.45 * flight) * toss
			local turn = math.floor(t / CYCLE)
			if t % CYCLE > TOSS and st.tossed ~= turn then
				st.tossed = turn
				if t % CYCLE < TOSS + 0.3 then
					tossCoin(st, frame * Vector3.new(1.2, 5, -1), 1.4)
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
	local shop = castle and castle:FindFirstChild("GoblinBank")
	local seller = shop and shop:FindFirstChild("Seller")
	if seller and (shops[shop] or seller:FindFirstChildWhichIsA("Bone", true)) then
		visit(shop)
	end
end

RunService.RenderStepped:Connect(function(dt)
	updateCoins(dt)
	local cam = workspace.CurrentCamera
	local camPos = cam and cam.CFrame.Position
	local now = os.clock()
	each(function(m)
		local st = shops[m]
		if st == nil then
			st = track(m) or false
			shops[m] = st
		end
		if st and camPos and (st.frame.Position - camPos).Magnitude < VIEW then
			animate(st, now, dt)
		end
	end)
	for m in pairs(shops) do
		if not m.Parent then
			shops[m] = nil
		end
	end
end)
