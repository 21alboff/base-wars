-- ModuleScript "Circus" -> ServerScriptService.Server.Trials
-- Как дерётся цирковая труппа (TrialRules.Monsters.Fakir, Juggler, Drummer). Monsters.think отдаёт каждому артисту его шаг
-- мысли целиком, tools — общие приёмы Monsters. Формы зон и пути — Shared.CircusRules, картинка — CircusFx.
-- Атрибуты для клиента: RingSpot — середина круга; BurnUntil — до каких пор горит струя или круг; BombSpot — куда летит бомба;
-- Drumming — гоблин бьёт в барабан; FinaleAt — факир втягивает огонь: последний номер.
-- Бомба и обруч — модели CircusBomb и CircusHoop рядом с артистом, их вид рисует клиент по атрибутам.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local R = require(Shared:WaitForChild("CircusRules"))

local Circus = { Fakir = {}, Juggler = {}, Drummer = {} }

local RED = Color3.fromRGB(230, 50, 40)
local ROOM = 9 -- ближе этого факир к герою не подходит
local AFTER = { stream = 1.75, ring = 1.05, bomb = 0.74, hoop = 0.8 } -- столько после удара доигрывает движение

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function mark(parent, size, cf, class)
	local p = Instance.new(class or "Part")
	p.Name = "BossMark"
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Material = Enum.Material.Neon
	p.Color = RED
	p.Transparency = 0.45
	p.Size, p.CFrame = size, cf
	p.Parent = parent
	return p
end

local function marks(m)
	local holder = Instance.new("Model")
	holder.Name = "BossMarks"
	holder.Parent = m.folder
	m.telegraph = holder -- уберёт clearTelegraph
	return holder
end

local function disc(parent, at, radius)
	local p = mark(parent, Vector3.new(0.2, radius * 2, radius * 2), CFrame.new(at) * CFrame.Angles(0, 0, math.rad(90)))
	p.Shape = Enum.PartType.Cylinder
	return p
end

-- Клин струи: две половины от ног факира вперёд, раздвинутые на TOUCH, между ними полоса. Красное кончается там же, где удар
local function wedge(parent, at)
	local half = math.rad(R.STREAM_HALF)
	local long, side = R.STREAM_R + R.TOUCH, R.TOUCH / math.cos(half)
	local wide = long * math.tan(half)
	mark(parent, Vector3.new(side * 2, 0.2, long), at * CFrame.new(0, 0, -long / 2))
	for _, s in ipairs({ -1, 1 }) do
		mark(parent, Vector3.new(0.2, long, wide), at * CFrame.fromMatrix(Vector3.new(s * (side + wide / 2), 0, -long / 2), Vector3.new(0, -s, 0), Vector3.new(0, 0, 1), Vector3.new(-s, 0, 0)), "WedgePart")
	end
end

-- Полоса, по которой покатится обруч
local function lane(parent, at)
	mark(parent, Vector3.new(R.HOOP_HALF * 2, 0.2, 14), at * CFrame.new(0, 0, -8))
end

-- Общее у труппы: чтобы два номера не приходились на один миг, и кто ещё на ногах
local troupes = setmetatable({}, { __mode = "k" }) -- [список существ боя] = { strikes = { [артист] = { время удара, приём } } }
local function troupe(m)
	local t = troupes[m.pack]
	if not t then
		t = { strikes = {} }
		troupes[m.pack] = t
	end
	return t
end

local function up(m)
	return not m.dead and m.hum.Health > 0 and m.model.Parent ~= nil
end

local function mate(m, kind)
	for _, o in ipairs(m.pack) do
		if o.kind == kind and o ~= m and up(o) then
			return o
		end
	end
	return nil
end

-- Свободен ли миг at для удара приёмом move; занимает его
local function book(m, at, move)
	local list = troupe(m).strikes
	for who, s in pairs(list) do
		if who ~= m and R.clash(move, at, s.move, s.at) and up(who) then
			return false
		end
	end
	list[m] = { at = at, move = move }
	return true
end

local function drumming(m)
	local d = mate(m, "Drummer")
	return d ~= nil and d.drumming == true
end

local function rest(m)
	return m.spec.cooldown * (drumming(m) and R.BEAT_REST or 1) * (m.finale and R.FINALE_REST or 1)
end

local function pace(m)
	return m.spec.speed * (m.raging and 2 or 1) * (drumming(m) and R.BEAT_PACE or 1)
end

------------------------------------------------------------------
-- Прицел: зона едет за героем, потом замирает и вспыхивает
------------------------------------------------------------------
local function inArena(m, p, far)
	local c = m.center or m.root.Position
	local d = flat(p - c)
	far = far or m.leash or 45
	d = d.Magnitude > far and d.Unit * far or d
	return Vector3.new(c.X + d.X, m.floorY + 0.15, c.Z + d.Z)
end

local function ahead(m, hero, move, tools, reach)
	local p = tools.ahead(m, hero, R.LEAD[move])
	local d = flat(p - m.root.Position)
	if reach and d.Magnitude > reach then
		p = m.root.Position + d.Unit * reach
	end
	return inArena(m, p)
end

local function face(m, dir)
	local pos = m.root.Position
	m.root.CFrame = CFrame.lookAt(pos, pos + dir)
	local floor = Vector3.new(pos.X, m.floorY + 0.15, pos.Z)
	return CFrame.lookAt(floor, floor + dir)
end

local function flash(holder)
	for _, p in ipairs(holder:GetChildren()) do
		p.Transparency = 0.15
	end
end

local SPOT = { ring = "RingSpot", bomb = "BombSpot" } -- приёмы, у которых метка — круг под героем
local REACH = { ring = R.RING_REACH, bomb = R.BOMB_REACH }
local function follow(m, now, hero, tools)
	local dt = math.clamp(now - (m.aimAt or now), 0, 0.3)
	m.aimAt = now
	if m.locked or not m.telegraph then
		return
	elseif now >= m.lockAt then
		m.locked = true
		flash(m.telegraph)
		return
	elseif hero.player ~= m.aimed then
		return -- тот, в кого целил, выбыл: зона остаётся на месте
	end
	local to = ahead(m, hero, m.move, tools, REACH[m.move])
	local dir = flat(to - m.root.Position)
	if SPOT[m.move] then
		local by = to - m.spot
		m.spot = to
		for _, p in ipairs(m.telegraph:GetChildren()) do
			p.CFrame += by
		end
		tools.show(m, SPOT[m.move], to)
		if dir.Magnitude > 1 then
			face(m, dir.Unit)
		end
	elseif dir.Magnitude > 1 then
		local look = m.strikeAt.LookVector
		local turn = math.atan2(look.Z * dir.X - look.X * dir.Z, look:Dot(dir))
		local most = R.TURN * dt
		local ground = face(m, CFrame.Angles(0, math.clamp(turn, -most, most), 0) * look)
		local by = ground * m.strikeAt:Inverse()
		m.strikeAt = ground
		for _, p in ipairs(m.telegraph:GetChildren()) do
			p.CFrame = by * p.CFrame
		end
	end
end

-- Замах. hitIn — через сколько после него придёт удар (бомбе ещё лететь): к этому мигу зона замирает за LOCK секунд
local function start(m, now, hero, move, tools, hitIn)
	local windup = m.spec.windups[move] * (m.finale and R.FINALE_FAST or 1)
	if not book(m, now + windup + (hitIn or 0), move) then
		return false
	end
	m.attacks += 1
	m.lastMove, m.move = move, move
	m.locked, m.aimAt, m.aimed = false, now, hero.player
	m.lockAt = math.min(now + windup, now + windup + (hitIn or 0) - R.lock(move, m.finale))
	m.hum:MoveTo(m.root.Position)
	local to = ahead(m, hero, move, tools, REACH[move])
	local dir = flat(to - m.root.Position)
	m.strikeAt = face(m, dir.Magnitude > 1 and dir.Unit or flat(m.root.CFrame.LookVector).Unit)
	if SPOT[move] then
		m.spot = to
		disc(marks(m), to, move == "ring" and R.RING_R or R.BOMB_R)
		tools.show(m, SPOT[move], to)
	elseif move == "stream" then
		wedge(marks(m), m.strikeAt)
	else
		lane(marks(m), m.strikeAt)
	end
	tools.windup(m, now, move, windup)
	return true
end

-- Общее начало мысли: оглушён, некого бить, замах, доигрывает движение. true — на этом шаг закончен
local function busy(m, now, heroes, hero, api, tools, finish)
	if now < m.stunUntil then
		if not m.windupUntil and m.telegraph and not m.burning then
			tools.clear(m)
		end
		return true
	end
	if not hero then
		m.hum:MoveTo(m.root.Position)
		tools.stopWindup(m)
		tools.clear(m)
		return true
	end
	if m.windupUntil then
		if now >= m.windupUntil then
			tools.stopWindup(m)
			finish(m, now, heroes, api, tools)
		else
			follow(m, now, hero, tools)
		end
		return true
	end
	return now < (m.holdUntil or 0)
end

------------------------------------------------------------------
-- Факир
------------------------------------------------------------------
local Fakir = Circus.Fakir

local function ignite(m, now, _, api, tools)
	local move = m.move
	local long = move == "stream" and R.STREAM_TIME or R.RING_TIME
	local srv = workspace:GetServerTimeNow()
	tools.show(m, "BurnUntil", srv + long)
	tools.show(m, "StrikeAt", srv)
	m.burning = { move = move, till = now + long, hit = {}, at = m.strikeAt, spot = m.spot }
	m.holdUntil = now + AFTER[move] * (m.finale and R.FINALE_FAST or 1)
	m.nextAttack = m.holdUntil + rest(m)
	api.broadcast(m.model, move == "ring" and m.spot or m.strikeAt * Vector3.new(0, 0, -9), "slam")
end

local function burn(m, now, heroes, api, tools)
	local b = m.burning
	for _, h in ipairs(heroes) do
		if not b.hit[h.player] and tools.caught(h, function(at)
			if b.move == "stream" then
				local p = b.at:PointToObjectSpace(at)
				return R.inStream(p.X, p.Z)
			end
			return R.inRing(at.X - b.spot.X, at.Z - b.spot.Z)
		end) then
			b.hit[h.player] = true -- один номер обжигает один раз
			tools.hit(m, h, m.spec.damage * (b.move == "ring" and m.spec.ringMult or 1), api, b.move == "ring" and b.spot or nil)
		end
	end
	if now >= b.till then
		m.burning = nil
		tools.clear(m)
	end
end

function Fakir.think(m, now, heroes, hero, api, tools)
	if m.burning then
		burn(m, now, heroes, api, tools)
	end
	if not m.finale and not m.windupUntil and not m.burning and now >= m.stunUntil and not mate(m, "Juggler") and not mate(m, "Drummer") then
		m.finale = true -- последний номер
		tools.show(m, "FinaleAt", workspace:GetServerTimeNow())
		m.hum:MoveTo(m.root.Position)
		m.holdUntil = now + R.FINALE_TIME
		m.nextAttack = m.holdUntil
		return
	end
	if busy(m, now, heroes, hero, api, tools, ignite) then
		return
	end
	local to = flat(hero.root.Position - m.root.Position)
	local dir = to.Magnitude > 0.1 and to.Unit or flat(m.root.CFrame.LookVector).Unit
	if now >= m.nextAttack then
		local move = R.pick(to.Magnitude, m.attacks + 1, m.lastMove)
		if move and start(m, now, hero, move, tools) then
			return
		end
	end
	m.hum.WalkSpeed = pace(m)
	if to.Magnitude > ROOM then
		m.hum:MoveTo(hero.root.Position - dir * (ROOM - 1))
	else
		m.hum:MoveTo(m.root.Position)
		m.root.CFrame = CFrame.lookAt(m.root.Position, m.root.Position + flat(m.root.CFrame.LookVector):Lerp(dir, 0.25))
	end
end

function Fakir.clear(m)
	m.burning = nil
end

------------------------------------------------------------------
-- Жонглёр: ездит дугой, бросает бомбы
------------------------------------------------------------------
local Juggler = Circus.Juggler
local HAND = Vector3.new(0.8, 4.4, -2.2) -- отсюда бомба вылетает

-- Бомба — мишень: невидимое тело с Humanoid, удар героя находит его как наводчиков города
local function bomb(m, now, api)
	local from = m.root.CFrame * CFrame.new(0, m.floorY - m.root.Position.Y, 0) * HAND
	local model = Instance.new("Model")
	model.Name = "CircusBomb"
	local p = mark(model, Vector3.new(4.5, 6, 4.5), CFrame.new(from))
	p.Name, p.Transparency, p.CanQuery, p.Material = "HumanoidRootPart", 1, true, Enum.Material.Plastic
	local hum = Instance.new("Humanoid")
	hum.RequiresNeck = false
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.Parent = model
	model.PrimaryPart = p
	local srv = workspace:GetServerTimeNow()
	model:SetAttribute("Down", "Отбил!")
	model:SetAttribute("From", from)
	model:SetAttribute("To", m.spot)
	model:SetAttribute("At", srv)
	model.Parent = m.folder
	local b = { model = model, part = p, from = from, to = m.spot, at = now, marks = m.telegraph }
	flash(b.marks) -- бомба вылетела, место больше не сдвинется: пора уходить
	m.telegraph = nil -- метка лежит, пока бомба не взорвётся
	m.bombs = m.bombs or {}
	table.insert(m.bombs, b)
	if api.own then
		api.own(model, m, function(who) -- who — чей удар. Отбил: 0 — улетела, nil — ещё высоко или уже отбита
			local t = os.clock() - b.at
			if b.batted or b.back or b.gone or t < R.BOMB_HIT_FROM then
				return nil
			end
			b.batted, b.who = true, who
			return 0
		end)
	end
end

-- Кому прилетит отбитая бомба: ближнему артисту
local function victim(m, at)
	local best, far = nil, math.huge
	for _, o in ipairs(m.pack) do
		if up(o) and (o.kind == "Fakir" or o.kind == "Juggler" or o.kind == "Drummer") then
			local d = flat(o.root.Position - at).Magnitude
			if d < far then
				best, far = o, d
			end
		end
	end
	return best
end

local function drop(b)
	b.gone = true
	if b.marks then
		b.marks:Destroy()
	end
	if b.model.Parent then
		b.model:Destroy()
	end
end

local function where(b, now)
	if b.back then
		return Vector3.new(R.fly(b.home.X, b.home.Y, b.home.Z, b.prey.root.Position.X, b.prey.root.Position.Y, b.prey.root.Position.Z, (now - b.back) / R.BOMB_BACK))
	end
	return Vector3.new(R.fly(b.from.X, b.from.Y, b.from.Z, b.to.X, b.to.Y, b.to.Z, (now - b.at) / R.BOMB_FLY))
end

local function blast(m, b, heroes, api, tools)
	local srv = workspace:GetServerTimeNow()
	if b.back then
		local o = b.prey
		if up(o) then
			local hurt = math.min(math.floor(o.hum.MaxHealth * R.BOMB_HURT + 0.5), o.hum.Health)
			o.hum:TakeDamage(hurt)
			if b.who and api.credit then -- урон бомбы — заслуга того, кто её отбил
				api.credit(b.who, hurt)
			end
			tools.show(o, "HurtAt", srv)
			tools.stopWindup(o)
			tools.clear(o)
			o.burning, o.holdUntil = nil, nil
			tools.stun(o, os.clock(), R.BOMB_STUN)
			tools.show(o, "BombedAt", srv)
			api.broadcast(o.model, o.root.Position, "stun")
		end
		m.model:SetAttribute("BlastSpot", o.root.Position)
	else
		for _, h in ipairs(heroes) do
			if tools.caught(h, function(at)
				return R.inCircle(at.X - b.to.X, at.Z - b.to.Z, R.BOMB_R)
			end) then
				tools.hit(m, h, m.spec.damage, api, b.to)
			end
		end
		api.broadcast(m.model, b.to, "slam")
		m.model:SetAttribute("BlastSpot", b.to)
	end
	m.model:SetAttribute("BlastAt", srv)
	drop(b)
end

local function bombs(m, now, heroes, api, tools)
	for i = #m.bombs, 1, -1 do
		local b = m.bombs[i]
		if b.batted and not b.back then
			local prey = victim(m, b.part.Position)
			if prey then
				b.back, b.home, b.prey = now, b.part.Position, prey
				if b.marks then
					b.marks:Destroy()
					b.marks = nil
				end
				b.model:SetAttribute("Home", b.home)
				b.model:SetAttribute("BackTo", prey.root.Position)
				b.model:SetAttribute("BackAt", workspace:GetServerTimeNow())
			end
		end
		if b.back and now >= b.back + R.BOMB_BACK or not b.back and now >= b.at + R.BOMB_FLY + R.BOMB_FUSE then
			table.remove(m.bombs, i)
			blast(m, b, heroes, api, tools)
		else
			b.part.CFrame = CFrame.new(where(b, now))
		end
	end
end

local function throw(m, now, _, api, tools)
	tools.show(m, "StrikeAt", workspace:GetServerTimeNow())
	m.holdUntil = now + AFTER.bomb
	m.nextAttack = m.holdUntil + rest(m)
	bomb(m, now, api)
end

function Juggler.think(m, now, heroes, hero, api, tools)
	if m.bombs then
		bombs(m, now, heroes, api, tools)
	end
	if busy(m, now, heroes, hero, api, tools, throw) then
		return
	end
	local to = flat(hero.root.Position - m.root.Position)
	if now >= m.nextAttack and to.Magnitude <= R.BOMB_REACH and start(m, now, hero, "bomb", tools, R.BOMB_FLY + R.BOMB_FUSE) then
		return
	end
	-- катается дугой за спиной труппы, перед героем не стоит
	local c = m.center or m.root.Position
	if not m.rideAt then
		local d = m.root.Position - c
		m.rideAngle, m.rideSide = math.atan2(d.X, d.Z), 1
	end
	local speed = pace(m)
	m.rideAngle += m.rideSide * speed / R.RIDE_R * math.min(0.3, now - (m.rideAt or now))
	m.rideAt = now
	local x, z = R.ride(m.rideAngle + m.rideSide * 0.35)
	local goal = inArena(m, Vector3.new(c.X + x, 0, c.Z + z))
	if flat(goal - hero.root.Position).Magnitude < 8 and now >= (m.turnAt or 0) then -- на героя не едет: разворот
		m.rideSide, m.turnAt = -m.rideSide, now + 1.5
	end
	m.hum.WalkSpeed = speed
	m.hum:MoveTo(goal)
end

function Juggler.clear(m)
	for _, b in ipairs(m.bombs or {}) do
		drop(b)
	end
	m.bombs = nil
end

------------------------------------------------------------------
-- Барабанщик: задаёт темп, между дробями катит обруч
------------------------------------------------------------------
local Drummer = Circus.Drummer

local function beat(m, on, tools)
	if m.drumming ~= on then
		m.drumming = on
		tools.show(m, "Drumming", on or nil)
	end
end

local function hoop(m, now, _, api, tools)
	tools.show(m, "StrikeAt", workspace:GetServerTimeNow())
	tools.clear(m)
	m.holdUntil = now + AFTER.hoop
	m.beatFrom = now + R.BEAT_STILL
	m.nextAttack = m.beatFrom + R.BEAT_FOR * m.spec.cooldown -- cooldown группы короче: обручи чаще
	local look = m.strikeAt.LookVector
	local from = m.strikeAt * Vector3.new(0, 0, -2)
	local model = Instance.new("Model")
	model.Name = "CircusHoop"
	model:SetAttribute("Pos", from)
	model:SetAttribute("Course", math.atan2(look.X, -look.Z))
	model:SetAttribute("At", workspace:GetServerTimeNow())
	model.Parent = m.folder
	m.hoops = m.hoops or {}
	table.insert(m.hoops, { model = model, x = from.X, z = from.Z, a = math.atan2(look.X, -look.Z), from = now, last = now, aim = m.aimed, due = {}, api = api })
end

local function hoops(m, now, heroes, api, tools)
	for i = #m.hoops, 1, -1 do
		local w = m.hoops[i]
		local goal = nil
		for _, h in ipairs(heroes) do
			goal = h.player == w.aim and h or goal
		end
		local x0, z0 = w.x, w.z
		local at = goal and goal.root.Position or Vector3.new(w.x, 0, w.z)
		w.x, w.z, w.a = R.roll(w.x, w.z, w.a, at.X, at.Z, math.min(0.3, now - w.last))
		w.last = now
		for _, h in ipairs(heroes) do
			local p = h.root.Position
			local feet = p.Y - 3 - m.floorY -- корень героя в 3 стадах над ногами
			local due = w.due[h.player]
			if due == nil then
				if tools.caught(h, function(q)
					return R.hoopHits(x0, z0, w.x, w.z, q.X, q.Z, feet)
				end) then
					w.due[h.player] = now + R.jumpLate(h.player:GetNetworkPing()) -- на экране игрока он мог уже прыгнуть
				end
			elseif due and feet > R.JUMP then
				w.due[h.player] = false -- прыжок дошёл до сервера: обруч прошёл под ним
			elseif due and now >= due then
				w.due[h.player] = false
				tools.hit(m, h, m.spec.damage, api)
			end
		end
		w.model:SetAttribute("Pos", Vector3.new(w.x, m.floorY, w.z))
		w.model:SetAttribute("Course", w.a)
		w.model:SetAttribute("At", workspace:GetServerTimeNow())
		local c = m.center or m.root.Position
		local out = flat(Vector3.new(w.x, 0, w.z) - c).Magnitude > (m.leash or 45) + 1
		if out or now >= w.from + R.HOOP_LIFE then
			w.done = w.done or now
			if w.model.Parent then
				w.model:Destroy()
			end
			if now >= w.done + R.JUMP_LATE_MAX then -- последний обожжённый ещё мог прыгнуть
				table.remove(m.hoops, i)
			end
		end
	end
end

function Drummer.think(m, now, heroes, hero, api, tools)
	if m.hoops then
		hoops(m, now, heroes, api, tools)
	end
	if not m.beatFrom then -- бой начался: сначала дробь
		m.beatFrom = now + 0.5
		m.nextAttack = now + R.BEAT_FOR * 0.6
	end
	if busy(m, now, heroes, hero, api, tools, hoop) then
		beat(m, false, tools)
		return
	end
	local to = flat(hero.root.Position - m.root.Position)
	local dir = to.Magnitude > 0.1 and to.Unit or flat(m.root.CFrame.LookVector).Unit
	if now >= m.nextAttack and to.Magnitude <= R.BEAT_NEAR + 8 and start(m, now, hero, "hoop", tools, math.min(1.2, to.Magnitude / R.HOOP_SPEED)) then
		beat(m, false, tools)
		return
	end
	if to.Magnitude > R.BEAT_NEAR then -- отстал от боя: подходит с барабаном за спиной
		beat(m, false, tools)
		m.hum.WalkSpeed = pace(m)
		m.hum:MoveTo(hero.root.Position - dir * (R.BEAT_NEAR - 6))
		return
	end
	m.hum:MoveTo(m.root.Position)
	m.root.CFrame = CFrame.lookAt(m.root.Position, m.root.Position + flat(m.root.CFrame.LookVector):Lerp(dir, 0.25))
	beat(m, now >= m.beatFrom, tools)
end

function Drummer.clear(m)
	for _, w in ipairs(m.hoops or {}) do
		if w.model.Parent then
			w.model:Destroy()
		end
	end
	m.hoops, m.drumming = nil, nil
	m.model:SetAttribute("Drumming", nil)
end

return Circus
