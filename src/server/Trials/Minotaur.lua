-- ModuleScript "Minotaur" -> ServerScriptService.Server.Trials
-- Как дерётся минотавр (TrialRules.Monsters.Minotaur). Monsters.think отдаёт ему шаг мысли целиком, tools — общие приёмы
-- Monsters: замах, метка, толчок, удар по герою. Формы зон и выбор приёма — Shared.MinotaurRules, движения — клипы BossLife.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local R = require(Shared:WaitForChild("MinotaurRules"))
local Combat = require(Shared:WaitForChild("HeroCombat")).new(require(Shared:WaitForChild("Config")))

local Minotaur = {}

local ROOM = 7 -- ближе к герою не подходит: секира длинная
local ROAR = 2.9 -- клип рёва
local SERIES_GAP, SERIES_REST = 0.15, 1.9 -- пауза внутри серии и после неё
local FURY_AFTER = 0.6 -- в ярости после удара стоит меньше, следующий замах его перебивает
local AFTER = { sweep = 1.3, slam = 1.4 } -- столько после удара доигрывает движение и стоит на месте
local RED, HOT = Color3.fromRGB(230, 50, 40), Color3.fromRGB(255, 130, 30)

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

-- Сектор из клиньев: на кусок дуги две половины равнобедренного треугольника
local SLICES = 10
local function sectorMarks(m, at)
	local holder = marks(m)
	local half = math.rad(R.SWEEP_HALF) / SLICES
	local reach = R.SWEEP_R + R.TOUCH -- метка кончается там же, где удар
	local tall, wide = reach * math.cos(half), reach * math.sin(half)
	for i = 1, SLICES do
		local slice = at * CFrame.Angles(0, -math.rad(R.SWEEP_HALF) + (2 * i - 1) * half, 0)
		for _, s in ipairs({ -1, 1 }) do
			-- прямой угол клина (низ сзади) — в середине края куска: оттуда −Y к краю дуги, +Z от угла к середине
			local cf = slice * CFrame.fromMatrix(Vector3.new(s * wide / 2, 0, -tall / 2), Vector3.new(0, -s, 0), Vector3.new(0, 0, 1), Vector3.new(-s, 0, 0))
			mark(holder, Vector3.new(0.2, tall, wide), cf, "WedgePart")
		end
	end
end

local function crackMarks(m, at, list)
	local holder = marks(m)
	for _, c in ipairs(list) do
		local w, l = R.shown(c)
		mark(holder, Vector3.new(w, 0.2, l), at * CFrame.new(c[1], 0, c[2]))
	end
	local core = mark(holder, Vector3.new(0.2, R.CORE * 2, R.CORE * 2), at * CFrame.Angles(0, 0, math.rad(90)))
	core.Shape = Enum.PartType.Cylinder
	return holder
end

local function start(m, now, dir, move, tools)
	local spec, pos = m.spec, m.root.Position
	m.attacks += 1
	m.lastMove, m.move = move, move
	m.hum:MoveTo(pos)
	m.root.CFrame = CFrame.lookAt(pos, pos + dir)
	m.strikePos = pos
	local ground = CFrame.lookAt(Vector3.new(pos.X, m.floorY + 0.15, pos.Z), Vector3.new(pos.X, m.floorY + 0.15, pos.Z) + dir)
	m.strikeAt = ground
	if move == "charge" then
		local c = m.center or pos
		m.dashDir, m.dashFrom = dir, pos
		m.dashLen = R.toWall(pos.X, pos.Z, dir.X, dir.Z, c.X, c.Z, (m.leash or 45) + 3)
		if m.dashLen < 6 then -- стоит у самой стены: разбегаться некуда
			m.move, m.lastMove = "sweep", "sweep"
			sectorMarks(m, ground)
		else
			local len = m.dashLen + R.NOSE
			tools.telegraph(m, Vector3.new(R.LANE + R.TOUCH, 0.2, len), ground * CFrame.new(0, 0, -len / 2))
		end
	elseif move == "sweep" then
		sectorMarks(m, ground)
	else
		m.slamAt = ground * CFrame.new(R.HIT_X, 0, R.HIT_Z)
		m.cracks = R.cracks(m.attacks)
		crackMarks(m, m.slamAt, m.cracks)
	end
	tools.windup(m, now, m.move, R.windup(m.move, spec.windups[m.move], m.fury))
end

local function rest(m, now)
	m.series = (m.series or 0) + 1
	if m.fury and m.series % R.SERIES ~= 0 then
		return now + SERIES_GAP
	end
	return now + (m.fury and SERIES_REST or m.spec.cooldown)
end

local function finish(m, now, heroes, api, tools)
	local spec, move = m.spec, m.move
	if move == "charge" then
		local time = m.dashLen / spec.dashSpeed
		m.dashUntil = now + time
		m.dashHit, m.dashDone, m.dashNow, m.dashSeen = {}, 0, 0, { { t = now, done = 0 } }
		tools.show(m, "DashUntil", workspace:GetServerTimeNow() + time)
		tools.push(m, m.dashDir * spec.dashSpeed, time)
		return
	end
	tools.show(m, "StrikeAt", workspace:GetServerTimeNow())
	m.holdUntil = now + AFTER[move] * (m.fury and FURY_AFTER or 1)
	m.nextAttack = math.max(m.holdUntil, rest(m, now))
	if move == "sweep" then
		tools.clear(m)
		for _, h in ipairs(heroes) do
			if tools.caught(h, function(at)
				local p = m.strikeAt:PointToObjectSpace(at)
				return R.inSweep(p.X, p.Z)
			end) then
				tools.hit(m, h, spec.damage, api)
			end
		end
	else
		for _, h in ipairs(heroes) do
			if tools.caught(h, function(at)
				local p = m.slamAt:PointToObjectSpace(at)
				return R.onCrack(m.cracks, p.X, p.Z, p.Y - 3)
			end) then -- корень героя в 3 стадах над ногами
				tools.hit(m, h, spec.damage * spec.slamMult, api, m.slamAt.Position)
			end
		end
		-- метка становится раскалённой трещиной и гаснет: урона она больше не несёт
		local holder = m.telegraph
		m.telegraph = nil
		if holder then
			for _, p in ipairs(holder:GetChildren()) do
				p.Color, p.Transparency = HOT, 0.15
			end
			for i = 1, 5 do
				task.delay(0.25 * i, function()
					for _, p in ipairs(holder:GetChildren()) do
						p.Transparency = 0.15 + 0.17 * i
					end
					if i == 5 then
						holder:Destroy()
					end
				end)
			end
		end
		api.broadcast(m.model, m.slamAt.Position, "slam")
	end
end

-- Бежит по полосе. Попадание считаем по тому месту, где игрок его видит (Combat.dashSeen), как у кабана
local function dash(m, now, heroes, api, tools)
	local dir = m.dashDir
	m.dashNow = math.max(m.dashNow, (m.root.Position - m.dashFrom):Dot(dir))
	local done = math.max(m.dashDone, Combat.dashSeen(m.dashSeen, now, m.dashNow))
	for _, h in ipairs(heroes) do
		local d = h.root.Position - m.dashFrom
		local along = d:Dot(dir)
		if not m.dashHit[h.player] and tools.caught(h, function(at)
			local o = at - m.dashFrom
			return math.abs(o.X * dir.Z - o.Z * dir.X) <= R.LANE / 2 + R.TOUCH * 0.5
		end) and along >= math.max(0, m.dashDone - 1.5) and along <= math.min(done + R.NOSE * 0.6, m.dashLen + R.NOSE) then
			m.dashHit[h.player] = true
			local out = dir:Cross(Vector3.yAxis) * (d:Dot(dir:Cross(Vector3.yAxis)) >= 0 and 1 or -1)
			tools.hit(m, h, m.spec.damage * m.spec.chargeMult, api, h.root.Position - out * 3 - dir) -- отбрасывает вбок с дороги, а не к стене
		end
	end
	m.dashDone = done
	if now >= m.dashUntil + Combat.DASH_SEEN then
		m.dashUntil = nil
		tools.clear(m)
		m.root.AssemblyLinearVelocity = Vector3.zero
		tools.show(m, "StunLen", R.STUCK)
		tools.stun(m, now, R.STUCK)
		m.nextAttack = now + R.STUCK + (m.fury and SERIES_GAP or 0.8)
		api.broadcast(m.model, m.root.Position, "stun")
	end
end

function Minotaur.think(m, now, heroes, hero, api, tools)
	if m.dashUntil then
		return dash(m, now, heroes, api, tools)
	end
	if now < m.stunUntil then
		return
	end
	if not hero then
		m.hum:MoveTo(m.root.Position)
		tools.stopWindup(m)
		tools.clear(m)
		return
	end
	if m.windupUntil then
		if now >= m.windupUntil then
			tools.stopWindup(m)
			finish(m, now, heroes, api, tools)
		end
		return
	end
	if now < (m.holdUntil or 0) then
		return
	end
	if not m.fury and not m.raging and m.hum.Health <= m.hum.MaxHealth * R.FURY_AT then
		m.fury, m.series = true, 0
		m.hum:MoveTo(m.root.Position)
		tools.show(m, "RoarAt", workspace:GetServerTimeNow())
		m.holdUntil = now + ROAR
		m.nextAttack = now + ROAR + 0.1
		return
	end
	local to = flat(hero.root.Position - m.root.Position)
	local dir = to.Magnitude > 0.1 and to.Unit or flat(m.root.CFrame.LookVector).Unit
	if now >= m.nextAttack then
		local move = R.pick(to.Magnitude, m.attacks + 1, now < m.nextAttack + R.CHASE and m.lastMove or nil)
		if move then
			return start(m, now, dir, move, tools)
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

return Minotaur
