-- ModuleScript "Robot" -> ServerScriptService.Server.Trials
-- Как дерётся медный робот (TrialRules.Monsters.Robot). Monsters.think отдаёт ему шаг мысли целиком, tools — общие приёмы
-- Monsters. Формы зон и выбор приёма — Shared.RobotRules, движения и лицо — клипы BossLife, волна и пар — RobotFx.
-- Атрибуты для лица: LandAt — удар попал, MissAt — промахнулся; WaveAt, WaveSpot — волна молота; LavaAt, LavaSpots — брызги.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local R = require(Shared:WaitForChild("RobotRules"))

local Robot = {}

local ROOM = 8 -- ближе к герою не подходит: сам широкий
local ROAR = 2 -- клип ярости
local FURY_REST = 0.65 -- в ярости паузы между приёмами короче
local FURY_WINDUP = { ladle = 0.8 } -- и ковш быстрее. От пилы, пара и молота с коротким замахом шагом не уйти (отчёт dot 308)
local AFTER = { saw = 0.9, steam = R.JET_TIME + 0.4, hammer = 0.95, ladle = 1.1 } -- столько после удара доигрывает движение
local RED, LAVA = Color3.fromRGB(230, 50, 40), Color3.fromRGB(255, 104, 20)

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

local function marks(m)
	local holder = Instance.new("Model")
	holder.Name = "BossMarks"
	holder.Parent = m.folder
	m.telegraph = holder -- уберёт clearTelegraph
	return holder
end

-- Сектор из клиньев: на кусок дуги две половины равнобедренного треугольника
local SLICES = 9
local function sector(m, at, radius, from, to)
	local holder = marks(m)
	local half = math.rad(to - from) / SLICES / 2
	local tall, wide = radius * math.cos(half), radius * math.sin(half)
	for i = 1, SLICES do
		local slice = at * CFrame.Angles(0, -math.rad(from) - (2 * i - 1) * half, 0)
		for _, s in ipairs({ -1, 1 }) do
			-- прямой угол клина (низ сзади) — в середине края куска: оттуда −Y к краю дуги, +Z от угла к середине
			local cf = slice * CFrame.fromMatrix(Vector3.new(s * wide / 2, 0, -tall / 2), Vector3.new(0, -s, 0), Vector3.new(0, 0, 1), Vector3.new(-s, 0, 0))
			mark(holder, Vector3.new(0.2, tall, wide), cf, "WedgePart")
		end
	end
end

-- Лицо: попал — ухмыляется, промазал — удивляется
local function judge(m, tools, landed)
	tools.show(m, landed and "LandAt" or "MissAt", workspace:GetServerTimeNow())
end

local function start(m, now, dir, dist, move, tools)
	local spec, pos = m.spec, m.root.Position
	m.attacks += 1
	m.lastMove, m.move = move, move
	m.hum:MoveTo(pos)
	m.root.CFrame = CFrame.lookAt(pos, pos + dir)
	local floor = Vector3.new(pos.X, m.floorY + 0.15, pos.Z)
	local ground = CFrame.lookAt(floor, floor + dir)
	m.strikeAt = ground
	if move == "saw" then
		-- метки шире самого приёма на TOUCH: красное кончается там же, где удар
		sector(m, ground, R.SAW_R + R.TOUCH, R.SAW_MID - R.SAW_HALF, R.SAW_MID + R.SAW_HALF)
	elseif move == "steam" then
		sector(m, ground, R.JET_R + R.TOUCH, R.JET_TO - R.JET_HALF, R.JET_FROM + R.JET_HALF)
	elseif move == "hammer" then
		m.slamAt = ground * Vector3.new(R.HIT_X, 0, R.HIT_Z)
		disc(marks(m), m.slamAt, R.HIT_R + R.TOUCH)
	else
		local holder = marks(m)
		m.spots = {}
		for _, p in ipairs(R.pools(dist, m.fury, m.attacks)) do
			local at = ground * Vector3.new(p[1], 0, p[2])
			local c = m.center or at
			if flat(at - c).Magnitude < (m.leash or 45) then
				table.insert(m.spots, at)
				disc(holder, at, R.POOL_R)
			end
		end
	end
	tools.windup(m, now, move, spec.windups[move] * (m.fury and FURY_WINDUP[move] or 1))
end

local function finish(m, now, heroes, api, tools)
	local spec, move = m.spec, m.move
	local srv = workspace:GetServerTimeNow()
	tools.show(m, "StrikeAt", srv)
	m.holdUntil = now + AFTER[move]
	m.nextAttack = m.holdUntil + spec.cooldown * (m.fury and FURY_REST or 1)
	if m.attacks % R.SERIES == 0 then
		m.overheatAt = m.holdUntil
	end
	if move == "saw" then
		tools.clear(m)
		local landed = false
		for _, h in ipairs(heroes) do
			if tools.caught(h, function(at)
				local p = m.strikeAt:PointToObjectSpace(at)
				return R.inSaw(p.X, p.Z)
			end) then
				landed = tools.hit(m, h, spec.damage, api) or landed
			end
		end
		judge(m, tools, landed)
	elseif move == "steam" then
		m.jet = { from = now, seen = 0, hit = {} }
	elseif move == "hammer" then
		tools.clear(m)
		local landed = {}
		for _, h in ipairs(heroes) do
			if tools.caught(h, function(at)
				return flat(at - m.slamAt).Magnitude <= R.HIT_R + R.TOUCH
			end) then
				landed[h.player] = tools.hit(m, h, spec.damage * spec.slamMult, api, m.slamAt) or nil
			end
		end
		m.waves = m.waves or {}
		for i = 1, m.fury and 2 or 1 do
			local from = now + (i - 1) * R.WAVE_NEXT
			table.insert(m.waves, { at = m.slamAt, from = from, seen = 0, hit = i == 1 and landed or {}, due = {}, last = i == (m.fury and 2 or 1) })
		end
		tools.show(m, "WaveSpot", m.slamAt)
		tools.show(m, "WaveCount", m.fury and 2 or 1)
		tools.show(m, "WaveAt", srv)
		api.broadcast(m.model, m.slamAt, "slam")
	else
		m.splash = { at = now + R.POOL_FLY, holder = m.telegraph, spots = m.spots }
		m.telegraph = nil -- метки живут, пока металл летит, и сами становятся лужами
		local list = {}
		for i, p in ipairs(m.spots) do
			list[i] = string.format("%.1f,%.1f,%.1f", p.X, p.Y, p.Z)
		end
		tools.show(m, "LavaSpots", table.concat(list, ";"))
		tools.show(m, "LavaAt", srv)
	end
end

------------------------------------------------------------------
-- То, что живёт дольше самого удара: струя, волны, лужи
------------------------------------------------------------------
local function jet(m, now, heroes, api, tools)
	local j = m.jet
	local t = now - j.from
	for _, h in ipairs(heroes) do
		if not j.hit[h.player] and tools.caught(h, function(at)
			local p = m.strikeAt:PointToObjectSpace(at)
			return R.inJet(p.X, p.Z, j.seen, t)
		end) then
			j.hit[h.player] = true -- одна струя обжигает один раз
			j.landed = tools.hit(m, h, m.spec.damage * m.spec.jetMult, api) or j.landed
		end
	end
	j.seen = t
	if t >= R.JET_TIME then
		m.jet = nil
		tools.clear(m)
		judge(m, tools, j.landed)
	end
end

local function waves(m, now, heroes, api, tools)
	for i = #m.waves, 1, -1 do
		local w = m.waves[i]
		local t = now - w.from
		if t >= 0 then
			for _, h in ipairs(heroes) do
				local up = h.root.Position.Y - 3 - m.floorY -- корень героя в 3 стадах над ногами
				local due = w.due[h.player]
				if due == nil then
					if not w.hit[h.player] and R.onWave(flat(h.root.Position - w.at).Magnitude, up, w.seen, t) then
						w.due[h.player] = t + R.jumpLate(h.player:GetNetworkPing()) -- на экране игрока герой мог уже прыгнуть
					end
				elseif due and up > R.WAVE_JUMP then
					w.due[h.player] = false -- прыжок дошёл до сервера: волна прошла под героем
				elseif due and t >= due then
					w.due[h.player] = false
					w.hit[h.player] = tools.hit(m, h, m.spec.damage * m.spec.waveMult, api, w.at) or nil
				end
			end
			w.seen = t
			if R.wave(t - R.JUMP_LATE_MAX) >= R.WAVE_R then -- и последний прыжок уже дошёл
				table.remove(m.waves, i)
				if w.last then
					judge(m, tools, next(w.hit) ~= nil)
				end
			end
		end
	end
end

local function pools(m, now, heroes, api, tools)
	local s = m.splash
	if s and now >= s.at then
		m.splash = nil
		m.lava = m.lava or {}
		local landed = false
		for _, p in ipairs(s.holder:GetChildren()) do
			p.Name, p.Color, p.Transparency = "LavaPool", LAVA, 0.1
		end
		for _, h in ipairs(heroes) do
			for _, at in ipairs(s.spots) do
				if tools.caught(h, function(p)
					return R.inPool(p.X - at.X, p.Z - at.Z, p.Y - 3 - m.floorY)
				end) then
					landed = tools.hit(m, h, m.spec.damage * m.spec.splashMult, api, at) or landed
					break
				end
			end
		end
		table.insert(m.lava, { holder = s.holder, spots = s.spots, till = now + R.POOL_LIFE, tick = now + R.POOL_TICK * 2 }) -- после брызг дать отскочить
		judge(m, tools, landed)
	end
	for i = #(m.lava or {}), 1, -1 do
		local l = m.lava[i]
		if now >= l.till then
			l.holder:Destroy()
			table.remove(m.lava, i)
		elseif now >= l.tick then
			l.tick = now + R.POOL_TICK
			for _, h in ipairs(heroes) do
				for _, at in ipairs(l.spots) do
					local d = h.root.Position - at
					if R.inPool(d.X, d.Z, h.root.Position.Y - 3 - m.floorY) then
						api.damageHero(h.player, math.max(1, math.floor(m.spec.damage * m.spec.poolMult + 0.5)), m.model, at, { kind = "light" }) -- жжёт, но не толкает
						break
					end
				end
			end
		end
	end
end

function Robot.think(m, now, heroes, hero, api, tools)
	if m.jet then
		jet(m, now, heroes, api, tools)
	end
	if m.waves then
		waves(m, now, heroes, api, tools)
	end
	if m.splash or m.lava then
		pools(m, now, heroes, api, tools)
	end
	if now < m.stunUntil or m.jet then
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
		m.fury = true
		m.hum:MoveTo(m.root.Position)
		tools.show(m, "RoarAt", workspace:GetServerTimeNow())
		m.holdUntil = now + ROAR
		m.nextAttack = now + ROAR + 0.1
		m.overheatAt = nil
		return
	end
	if m.overheatAt then
		m.overheatAt = nil
		m.hum:MoveTo(m.root.Position)
		tools.show(m, "OverheatAt", workspace:GetServerTimeNow())
		tools.stun(m, now, R.OVERHEAT)
		m.nextAttack = now + R.OVERHEAT + 0.3
		api.broadcast(m.model, m.root.Position, "stun")
		return
	end
	local to = flat(hero.root.Position - m.root.Position)
	local dir = to.Magnitude > 0.1 and to.Unit or flat(m.root.CFrame.LookVector).Unit
	if now >= m.nextAttack then
		return start(m, now, dir, to.Magnitude, R.pick(to.Magnitude, m.attacks + 1, m.lastMove), tools)
	end
	m.hum.WalkSpeed = m.spec.speed * (m.raging and 2 or 1)
	if to.Magnitude > ROOM then
		m.hum:MoveTo(hero.root.Position - dir * (ROOM - 1))
	else
		m.hum:MoveTo(m.root.Position)
		m.root.CFrame = CFrame.lookAt(m.root.Position, m.root.Position + flat(m.root.CFrame.LookVector):Lerp(dir, 0.25))
	end
end

-- Робот пал или бой кончился: лужи и волны уходят вместе с ним
function Robot.clear(m)
	for _, l in ipairs(m.lava or {}) do
		l.holder:Destroy()
	end
	if m.splash then
		m.splash.holder:Destroy()
	end
	m.lava, m.splash, m.waves, m.jet = nil, nil, nil, nil
end

return Robot
