-- ModuleScript "Paladin" -> ServerScriptService.Server.Trials
-- Как дерётся паладин тьмы (TrialRules.Monsters.Paladin). Monsters.think отдаёт ему шаг мысли целиком, tools — общие приёмы
-- Monsters. Когда что бьёт и формы зон — Shared.PaladinRules, движения — клипы BossLife, свет и лучи — PaladinFx.
-- Приём — клип целиком. Атрибуты для клиента: Act — имя приёма, ActAt — когда начат, ActRate — во сколько раз быстрее;
-- ThrowReach — докуда летит молот; HolySpots — круги света; RaysWay — куда кружат лучи; Fury — молитва удалась.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local R = require(Shared:WaitForChild("PaladinRules"))

local Paladin = {}

local ROOM = 8 -- ближе к герою не подходит: молот длинный
local RED, LIGHT = Color3.fromRGB(230, 50, 40), Color3.fromRGB(255, 206, 96)
local rng = Random.new()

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

local function disc(parent, at, radius)
	local p = mark(parent, Vector3.new(0.2, radius * 2, radius * 2), CFrame.new(at) * CFrame.Angles(0, 0, math.rad(90)))
	p.Shape = Enum.PartType.Cylinder
	return p
end

local function marks(m, tools)
	tools.clear(m)
	local holder = Instance.new("Model")
	holder.Name = "BossMarks"
	holder.Parent = m.folder
	m.telegraph = holder -- уберёт clearTelegraph
	return holder
end

-- Веер из клиньев: на кусок дуги две половины равнобедренного треугольника
local SLICES = 10
local function fan(holder, at)
	local half = math.rad(R.SWING_HALF) / SLICES
	local reach = R.SWING_R + R.TOUCH -- метка кончается там же, где удар
	local tall, wide = reach * math.cos(half), reach * math.sin(half)
	for i = 1, SLICES do
		local slice = at * CFrame.Angles(0, -math.rad(R.SWING_HALF) + (2 * i - 1) * half, 0)
		for _, s in ipairs({ -1, 1 }) do
			-- прямой угол клина (низ сзади) — в середине края куска: оттуда −Y к краю дуги, +Z от угла к середине
			local cf = slice * CFrame.fromMatrix(Vector3.new(s * wide / 2, 0, -tall / 2), Vector3.new(0, -s, 0), Vector3.new(0, 0, 1), Vector3.new(-s, 0, 0))
			mark(holder, Vector3.new(0.2, tall, wide), cf, "WedgePart")
		end
	end
end

local function face(m, dir)
	local pos = m.root.Position
	m.root.CFrame = CFrame.lookAt(pos, pos + dir)
	local floor = Vector3.new(pos.X, m.floorY + 0.15, pos.Z)
	return CFrame.lookAt(floor, floor + dir)
end

-- Пока приём не выбрал место, паладин вместе с меткой поворачивается за героем
local function follow(m, hero, dt, lead, tools)
	if not hero or hero.player ~= m.act.aimed then
		return -- тот, в кого целил, выбыл: зона остаётся на месте
	end
	local dir = flat(tools.ahead(m, hero, lead) - m.root.Position)
	if dir.Magnitude < 1 then
		return
	end
	local look = m.strikeAt.LookVector
	local turn = math.atan2(look.Z * dir.X - look.X * dir.Z, look:Dot(dir))
	local most = R.TURN * dt
	local ground = face(m, CFrame.Angles(0, math.clamp(turn, -most, most), 0) * look)
	local by = ground * m.strikeAt:Inverse()
	m.strikeAt = ground
	for _, p in ipairs(m.telegraph and m.telegraph:GetChildren() or {}) do
		p.CFrame = by * p.CFrame
	end
end

local function flash(m) -- метка замерла: вспыхнула
	for _, p in ipairs(m.telegraph and m.telegraph:GetChildren() or {}) do
		p.Transparency = 0.15
	end
end

local function toWall(m, dir) -- сколько стадов от паладина до стены
	local c = m.center or m.root.Position
	local o, r = flat(m.root.Position - c), (m.leash or 45) + 3
	local along = o:Dot(dir)
	return math.sqrt(math.max(0, along * along + r * r - o:Dot(o))) - along
end

-- Полоса броска кончается там же, где удар: молот достаёт на HEAD дальше точки разворота. Начинается в двух стадах, за стену не лезет
local function lane(m)
	local far = math.min(m.reach + R.HEAD, math.max(toWall(m, m.strikeAt.LookVector) + 1, 14))
	return Vector3.new((R.THROW_HALF + R.TOUCH) * 2, 0.2, far - 2), m.strikeAt * CFrame.new(0, 0, -(far + 2) / 2)
end

local function strike(m, heroes, damage, inside, api, tools, from)
	local landed = {}
	for _, h in ipairs(heroes) do
		if tools.caught(h, inside) then
			landed[h.player] = tools.hit(m, h, damage, api, from) or nil
		end
	end
	return landed
end

local function begin(m, now, move, len, rate)
	local srv = workspace:GetServerTimeNow()
	m.act = { move = move, at = now, seen = 0, rate = rate or 1, did = {}, len = len }
	m.windupUntil = now + len / m.act.rate -- пока идёт приём, удары героев его не сбивают
	m.hum:MoveTo(m.root.Position)
	m.model:SetAttribute("ActRate", m.act.rate)
	m.model:SetAttribute("Act", move)
	m.model:SetAttribute("ActAt", srv)
end

local function finish(m, now, rest, tools)
	m.act, m.windupUntil = nil, nil
	m.nextAttack = now + rest
	tools.clear(m)
end

local function start(m, now, dir, hero, move, heroes, tools)
	m.attacks += 1
	m.lastMove, m.move = move, move
	m.strikeAt = face(m, dir)
	begin(m, now, move, R.LEN[move], m.fury and move ~= "rays" and R.FURY or 1)
	m.act.aimed = hero.player
	if move == "combo" then
		fan(marks(m, tools), m.strikeAt)
	elseif move == "throw" then
		m.reach = R.REACH
		mark(marks(m, tools), lane(m))
	elseif move == "eclipse" then
		local c, list, text = m.center or m.root.Position, {}, {}
		for i, h in ipairs(heroes) do
			list[i] = { h.root.Position.X - c.X, h.root.Position.Z - c.Z }
		end
		local holder = marks(m, tools)
		m.holy = {}
		for i, p in ipairs(R.holy(list, m.leash or 45, function()
			return rng:NextNumber()
		end)) do
			m.holy[i] = Vector3.new(c.X + p[1], m.floorY + 0.15, c.Z + p[2])
			disc(holder, m.holy[i], R.HOLY_R).Color = LIGHT
			text[i] = string.format("%.1f,%.1f", m.holy[i].X, m.holy[i].Z)
		end
		tools.show(m, "HolySpots", table.concat(text, ";"))
	elseif move == "rays" then
		m.way = m.attacks % 2 == 0 and 1 or -1
		tools.show(m, "RaysWay", m.way)
		local holder = marks(m, tools)
		for i = 0, R.BEAMS - 1 do
			mark(holder, Vector3.new(R.BEAM_HALF * 2, 0.2, R.BEAM_LEN),
				m.strikeAt * CFrame.Angles(0, -R.rays(0, m.way) - i * 2 * math.pi / R.BEAMS, 0) * CFrame.new(0, 0, -R.BEAM_LEN / 2))
		end
	end
end

------------------------------------------------------------------
-- Что происходит внутри приёма. t — секунда клипа, was — прошлый шаг, passed(с) — один раз, когда пройдена
------------------------------------------------------------------
local step = {}

function step.combo(m, t, dt, passed, heroes, hero, api, tools)
	local spec = m.spec
	for _, at in ipairs(R.SWINGS) do
		if passed(at) then
			strike(m, heroes, spec.damage, function(p)
				local q = m.strikeAt:PointToObjectSpace(p)
				return R.inSwing(q.X, q.Z)
			end, api, tools)
		end
	end
	if passed(R.SLAM_SHOW) then
		disc(marks(m, tools), m.strikeAt * Vector3.new(R.SLAM_X, 0, R.SLAM_Z), R.SLAM_R)
	end
	if t >= R.SLAM_SHOW and t < R.SLAM_LOCK then
		follow(m, hero, dt, 0.7, tools)
	elseif passed(R.SLAM_LOCK) then
		flash(m)
	end
	if passed(R.SLAM) then
		local at = m.strikeAt * Vector3.new(R.SLAM_X, 0, R.SLAM_Z)
		tools.clear(m)
		strike(m, heroes, spec.damage * spec.slamMult, function(p)
			local q = m.strikeAt:PointToObjectSpace(p)
			return R.inSlam(q.X, q.Z)
		end, api, tools, at)
		api.broadcast(m.model, at, "slam")
	end
end

function step.throw(m, t, dt, passed, heroes, hero, api, tools)
	if t < R.THROW_LOCK then
		follow(m, hero, dt, 0.6, tools)
	elseif passed(R.THROW_LOCK) then -- за стену молот не улетает
		m.reach = math.clamp(toWall(m, m.strikeAt.LookVector), 14, R.REACH)
		tools.show(m, "ThrowReach", m.reach)
		for _, p in ipairs(m.telegraph and m.telegraph:GetChildren() or {}) do
			p.Size, p.CFrame = lane(m)
		end
		flash(m)
	end
	local a = m.act
	for i, part in ipairs({ { R.THROW, R.FAR_TO }, { R.FAR_TO, R.CATCH } }) do -- туда и обратно: каждый раз задевает один раз
		local from, to = math.max(a.seen, part[1]), math.min(t, part[2])
		if to > from then
			a.hit = a.hit or { {}, {} }
			for _, h in ipairs(heroes) do
				if not a.hit[i][h.player] and tools.caught(h, function(p)
					local q = m.strikeAt:PointToObjectSpace(p)
					return R.onThrow(q.X, q.Z, from, to, m.reach)
				end) then
					local side = m.strikeAt:PointToObjectSpace(h.root.Position).X >= 0 and 1 or -1 -- отбрасывает вбок с дороги
					a.hit[i][h.player] = tools.hit(m, h, m.spec.damage * m.spec.throwMult, api, h.root.Position - m.strikeAt.RightVector * side * 3)
				end
			end
		end
	end
	if passed(R.CATCH) then
		tools.clear(m)
	end
end

function step.eclipse(m, _, _, passed, heroes, _, api, tools)
	if passed(R.ECLIPSE) then
		tools.clear(m)
		strike(m, heroes, m.spec.damage * m.spec.eclipseMult, function(p)
			for _, at in ipairs(m.holy) do
				if R.inHoly(p.X - at.X, p.Z - at.Z) then
					return false
				end
			end
			return true
		end, api, tools)
		api.broadcast(m.model, m.strikeAt * Vector3.new(R.SLAM_X, 0, R.SLAM_Z), "slam")
	end
end

function step.rays(m, t, _, passed, heroes, _, api, tools)
	if passed(R.RAYS_FROM) then
		tools.clear(m) -- дальше лучи рисует клиент: на сервере десять шагов в секунду, они бы дёргались
	end
	if t < R.RAYS_FROM or t > R.RAYS_TO then
		return
	end
	local a = m.act
	a.burnt = a.burnt or {}
	for _, h in ipairs(heroes) do
		if t >= (a.burnt[h.player] or 0) and tools.caught(h, function(p)
			local q = m.strikeAt:PointToObjectSpace(p)
			return R.inRays(q.X, q.Z, t, m.way)
		end) and tools.hit(m, h, m.spec.damage * m.spec.rayMult, api, nil, "weak") then
			a.burnt[h.player] = t + R.RAYS_AGAIN
		end
	end
end

function step.burst(m, _, _, passed, heroes, _, api, tools)
	if passed(R.BURST) then
		tools.clear(m)
		m.fury = true
		tools.show(m, "Fury", true)
		strike(m, heroes, m.spec.damage * m.spec.burstMult, function(p)
			return flat(p - m.root.Position).Magnitude <= R.BURST_R
		end, api, tools)
		api.broadcast(m.model, m.root.Position, "slam")
	end
end

-- Молитва: сначала на колено, потом копит силу. Сбили — оглушён, нет — вспышка
local function pray(m, now, tools)
	local a = m.act
	if m.prayFrom - m.hum.Health >= m.hum.MaxHealth * R.PRAY_BREAK then
		m.act, m.windupUntil = nil, nil
		tools.clear(m)
		tools.show(m, "ActRate", 1)
		tools.show(m, "Act", "broken")
		tools.show(m, "ActAt", workspace:GetServerTimeNow())
		tools.stun(m, now, R.STUN)
		m.nextAttack = now + R.STUN + 0.3
		return
	end
	if a.move == "kneel" and now - a.at >= R.KNEEL then
		begin(m, now, "pray", R.PRAY)
		disc(marks(m, tools), m.strikeAt.Position, R.BURST_R)
	elseif a.move == "pray" and now - a.at >= R.PRAY then
		begin(m, now, "burst", R.LEN.burst)
		flash(m)
	end
end

function Paladin.think(m, now, heroes, hero, api, tools)
	local dt = math.clamp(now - (m.thought or now), 0, 0.3)
	m.thought = now
	if now < m.stunUntil and not m.act then
		return
	end
	if not hero then
		m.hum:MoveTo(m.root.Position)
		if m.act then
			finish(m, now, 0.5, tools)
			tools.show(m, "ActAt", nil)
		end
		return
	end
	local a = m.act
	if a then
		if a.move == "kneel" or a.move == "pray" then
			return pray(m, now, tools)
		end
		local t = (now - a.at) * a.rate
		step[a.move](m, t, dt, function(at)
			if t < at or a.did[at] then
				return false
			end
			a.did[at] = true
			return true
		end, heroes, hero, api, tools)
		a.seen = t
		if m.act == a and t >= a.len then
			finish(m, now, m.spec.cooldown / (m.fury and R.FURY or 1), tools)
		end
		return
	end
	local to = flat(hero.root.Position - m.root.Position)
	local dir = to.Magnitude > 0.1 and to.Unit or flat(m.root.CFrame.LookVector).Unit
	if not m.prayed and not m.raging and m.hum.Health <= m.hum.MaxHealth * R.PRAY_AT then
		m.prayed, m.prayFrom = true, m.hum.Health
		m.strikeAt = face(m, dir)
		begin(m, now, "kneel", R.KNEEL)
		return
	end
	if now >= m.nextAttack then
		local move = R.pick(to.Magnitude, m.attacks + 1, m.lastMove, toWall(m, dir))
		if move then
			return start(m, now, dir, hero, move, heroes, tools)
		end
	end
	m.hum.WalkSpeed = m.spec.speed * (m.raging and 2 or 1)
	if to.Magnitude > ROOM then
		m.hum:MoveTo(hero.root.Position - dir * (ROOM - 1))
	else
		m.hum:MoveTo(m.root.Position)
		m.root.CFrame = CFrame.lookAt(m.root.Position, m.root.Position + flat(m.root.CFrame.LookVector):Lerp(dir, 0.25))
	end
end

return Paladin
