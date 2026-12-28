-- ModuleScript "Gravedigger" -> ServerScriptService.Server.Trials
-- Как дерётся могильщик (TrialRules.Monsters.Gravedigger) и поднятые им скелеты (Bones). Monsters.think отдаёт им шаг мысли
-- целиком, tools — общие приёмы Monsters. Формы зон и выбор приёма — Shared.GravediggerRules, движения — клипы BossLife,
-- свет фонаря, земля и яма — GravediggerFx, вид скелета — NecroLook.
-- Герою пишутся атрибуты SlowUntil и SlowMult (земля в глазах) и PitUntil (провалился): скорость держит HeroCombat.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local R = require(Shared:WaitForChild("GravediggerRules"))

local Gravedigger = { Bones = {} }

local ROOM = 8 -- ближе к герою не подходит: лопата длинная
local RAISE, KNOCK = 2.8, 1.6 -- клип RaiseBones и миг, когда скелеты встают
local AFTER = { slap = 1.1, throw = 0.95, pit = 0.75 } -- столько после удара доигрывает движение: бить его тогда
local RED, EARTH = Color3.fromRGB(230, 50, 40), Color3.fromRGB(26, 19, 16)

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

-- Веер из клиньев: на кусок дуги две половины равнобедренного треугольника
local SLICES = 6
local function fan(m, at)
	local holder = marks(m)
	local half = math.rad(R.THROW_HALF) / SLICES
	local tall, wide = R.THROW_R * math.cos(half), R.THROW_R * math.sin(half)
	for i = 1, SLICES do
		local slice = at * CFrame.Angles(0, math.rad(R.THROW_HALF) - (2 * i - 1) * half, 0)
		for _, s in ipairs({ -1, 1 }) do
			-- прямой угол клина (низ сзади) — в середине края куска: оттуда −Y к краю дуги, +Z от угла к середине
			local cf = slice * CFrame.fromMatrix(Vector3.new(s * wide / 2, 0, -tall / 2), Vector3.new(0, -s, 0), Vector3.new(0, 0, 1), Vector3.new(-s, 0, 0))
			mark(holder, Vector3.new(0.2, tall, wide), cf, "WedgePart")
		end
	end
end

-- Герой ещё жив: павшему ни яму, ни землю в глаза не пишем, иначе они достанутся ему после возрождения
local function standing(h)
	local body = h.root.Parent
	local hum = body and body:FindFirstChildOfClass("Humanoid")
	return not hum or hum.Health > 0
end

-- Куда целить: туда, где герой будет через LEAD секунд
local function ahead(m, hero, move, tools)
	local p = tools.ahead(m, hero, R.LEAD[move])
	local d = flat(p - m.root.Position)
	if move == "slap" and d.Magnitude > 2 then -- лопата падает левее середины: целит ею, а не собой
		p -= d.Unit:Cross(Vector3.yAxis) * R.SLAP_X
	end
	return Vector3.new(p.X, m.floorY + 0.15, p.Z)
end

local function face(m, dir)
	local pos = m.root.Position
	m.root.CFrame = CFrame.lookAt(pos, pos + dir)
	local floor = Vector3.new(pos.X, m.floorY + 0.15, pos.Z)
	return CFrame.lookAt(floor, floor + dir)
end

-- Пока замах не дошёл до LOCK, зона идёт за героем; потом замирает и вспыхивает
local function follow(m, now, hero, tools)
	local dt = math.clamp(now - (m.aimAt or now), 0, 0.3)
	m.aimAt = now
	if m.locked or not m.telegraph then
		return
	elseif now >= m.windupUntil - R.LOCK[m.move] then
		m.locked = true
		for _, p in ipairs(m.telegraph:GetChildren()) do
			p.Transparency = 0.15
		end
		return
	elseif hero.player ~= m.aimed then
		return -- тот, в кого целил, выбыл: зона остаётся на месте
	end
	local to = ahead(m, hero, m.move, tools)
	local dir = flat(to - m.root.Position)
	if m.move == "pit" then
		local by = to - m.pitAt
		m.pitAt = to
		for _, p in ipairs(m.telegraph:GetChildren()) do
			p.CFrame += by
		end
		tools.show(m, "PitSpot", to)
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

local function start(m, now, dir, hero, move, tools)
	m.attacks += 1
	m.lastMove, m.move = move, move
	m.locked, m.aimAt, m.aimed = false, now, hero.player
	m.hum:MoveTo(m.root.Position)
	local aim = flat(ahead(m, hero, move, tools) - m.root.Position)
	local ground = face(m, move ~= "pit" and aim.Magnitude > 2 and aim.Unit or dir)
	m.strikeAt = ground
	if move == "slap" then
		local len = R.SLAP_FAR - R.SLAP_NEAR + 2 * R.TOUCH -- рисуем там, где бьёт
		mark(marks(m), Vector3.new((R.SLAP_HALF + R.TOUCH) * 2, 0.2, len), ground * CFrame.new(R.SLAP_X, 0, R.TOUCH - R.SLAP_NEAR - len / 2))
	elseif move == "throw" then
		fan(m, ground)
	else
		m.pitAt = ahead(m, hero, move, tools)
		disc(marks(m), m.pitAt, R.PIT_R)
		tools.show(m, "PitSpot", m.pitAt)
	end
	tools.windup(m, now, move, m.spec.windups[move])
end

-- Герой провалился: стоит PIT_HOLD секунд, и могильщик его в это время не добивает. Урон не прошёл — яма не держит.
-- Возвращает, считать ли эту яму пройденной: только что битого другим ударом она поймает мигом позже
local function trap(m, now, h, api, tools)
	local result = api.damageHero(h.player, math.max(1, math.floor(m.spec.damage * m.spec.pitMult + 0.5)), m.model, m.root.Position, { kind = "light", knock = "none" }) -- не толкает: иначе вылетел бы из ямы
	if result ~= "hit" and result ~= "blocked" then
		return result == "dodged"
	end
	if not standing(h) then
		return true
	end
	local srv = workspace:GetServerTimeNow()
	h.player:SetAttribute("PitUntil", srv + R.PIT_HOLD)
	tools.show(m, "FellAt", srv)
	m.nextAttack = math.max(m.nextAttack, now + R.PIT_HOLD + 0.3)
	return true
end

local function finish(m, now, heroes, api, tools)
	local spec, move = m.spec, m.move
	tools.show(m, "StrikeAt", workspace:GetServerTimeNow())
	m.holdUntil = now + AFTER[move]
	m.nextAttack = m.holdUntil + spec.cooldown
	if move == "slap" then
		tools.clear(m)
		for _, h in ipairs(heroes) do
			if tools.caught(h, function(at)
				local p = m.strikeAt:PointToObjectSpace(at)
				return R.inSlap(p.X, p.Z)
			end) then
				tools.hit(m, h, spec.damage * spec.slapMult, api)
			end
		end
		api.broadcast(m.model, m.strikeAt * Vector3.new(R.SLAP_X, 0, -7.5), "slam")
	elseif move == "throw" then
		tools.clear(m)
		for _, h in ipairs(heroes) do
			if tools.caught(h, function(at)
				local p = m.strikeAt:PointToObjectSpace(at)
				return R.inThrow(p.X, p.Z)
			end) and tools.hit(m, h, spec.damage * spec.throwMult, api) and standing(h) then
				h.player:SetAttribute("SlowMult", R.SLOW)
				h.player:SetAttribute("SlowUntil", workspace:GetServerTimeNow() + R.SLOW_TIME)
			end
		end
	else
		local holder = m.telegraph
		m.telegraph = nil -- метка сама становится ямой: красный край остаётся, середина чернеет
		if holder then
			local hole = disc(holder, m.pitAt + Vector3.new(0, 0.12, 0), R.PIT_R - 0.35)
			hole.Name, hole.Material, hole.Color, hole.Transparency = "GravePit", Enum.Material.Ground, EARTH, 0
		end
		m.pits = m.pits or {}
		table.insert(m.pits, { at = m.pitAt, holder = holder, till = now + R.PIT_LIFE, hit = {} })
		tools.show(m, "PitAt", workspace:GetServerTimeNow())
	end
end

-- Открытые ямы: проваливается каждый, кто в ней стоит или шагнул в неё, но в одну яму один раз
local function pits(m, now, heroes, api, tools)
	for i = #m.pits, 1, -1 do
		local pit = m.pits[i]
		for _, h in ipairs(heroes) do
			if not pit.hit[h.player] and tools.caught(h, function(at)
				local d = at - pit.at
				return R.inPit(d.X, d.Z, at.Y - 3 - m.floorY)
			end) then -- корень героя в 3 стадах над ногами
				pit.hit[h.player] = trap(m, now, h, api, tools) or nil
			end
		end
		if now >= pit.till then
			if pit.holder then
				pit.holder:Destroy()
			end
			table.remove(m.pits, i)
		end
	end
end

-- Скелеты встают по бокам от могильщика, между ним и героем
local function raise(m, api)
	m.servants = m.servants or {}
	local look = flat(m.root.CFrame.LookVector).Unit
	local right = look:Cross(Vector3.yAxis)
	local c, far = m.center or m.root.Position, (m.leash or 45) - 4
	for i = 1, R.BONES do
		local side = i % 2 == 0 and 1 or -1
		local at = flat(m.root.Position + look * 3 + right * side * 6 - c)
		at = c + (at.Magnitude > far and at.Unit * far or at)
		local servant = api.summon and api.summon(m, "Bones", Vector3.new(at.X, m.floorY, at.Z), math.max(1, math.floor(m.hum.MaxHealth * R.BONES_HP + 0.5)))
		if servant then
			table.insert(m.servants, servant)
		end
	end
end

function Gravedigger.think(m, now, heroes, hero, api, tools)
	if m.pits then
		pits(m, now, heroes, api, tools)
	end
	if m.raiseAt and now >= m.raiseAt then
		m.raiseAt = nil
		raise(m, api)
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
		else
			follow(m, now, hero, tools)
		end
		return
	end
	if now < (m.holdUntil or 0) then
		return
	end
	if not m.called and not m.raging and m.hum.Health <= m.hum.MaxHealth * R.BONES_AT then
		m.called = true
		m.hum:MoveTo(m.root.Position)
		tools.show(m, "RoarAt", workspace:GetServerTimeNow())
		m.raiseAt = now + KNOCK
		m.holdUntil = now + RAISE
		m.nextAttack = now + RAISE + 0.4
		return
	end
	local to = flat(hero.root.Position - m.root.Position)
	local dir = to.Magnitude > 0.1 and to.Unit or flat(m.root.CFrame.LookVector).Unit
	if now >= m.nextAttack then
		local move = R.pick(to.Magnitude, m.attacks + 1, m.lastMove)
		if move then
			return start(m, now, dir, hero, move, tools)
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

-- Бой для героя кончился (вышел, пал, победил): яма и земля в глазах не идут за ним в другое место
function Gravedigger.release(player)
	for _, name in ipairs({ "PitUntil", "SlowUntil", "SlowMult" }) do
		player:SetAttribute(name, nil)
	end
end

-- Могильщик пал или бой кончился: ямы закрываются, скелеты рассыпаются
function Gravedigger.clear(m)
	for _, pit in ipairs(m.pits or {}) do
		if pit.holder then
			pit.holder:Destroy()
		end
	end
	for _, s in ipairs(m.servants or {}) do
		if not s.dead and s.model.Parent then
			s.hum.Health = 0
		end
	end
	m.pits, m.servants, m.raiseAt = nil, nil, nil
end

------------------------------------------------------------------
-- Скелет: идёт к герою, останавливается, замахивается по кругу перед собой
------------------------------------------------------------------
local Bones = Gravedigger.Bones
local RISE = 0.9 -- столько вылезает из песка
local REST = 0.5 -- после удара стоит

function Bones.think(m, now, heroes, hero, api, tools)
	m.risen = m.risen or now + RISE
	if now < m.risen or now < m.stunUntil then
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
			tools.clear(m)
			tools.show(m, "StrikeAt", workspace:GetServerTimeNow())
			m.nextAttack = now + m.spec.cooldown
			m.holdUntil = now + REST
			for _, h in ipairs(heroes) do
				if tools.caught(h, function(at)
					return flat(at - m.biteAt).Magnitude <= R.BITE_R + R.TOUCH
				end) then
					tools.hit(m, h, m.spec.damage, api)
				end
			end
		end
		return
	end
	if now < (m.holdUntil or 0) then
		return
	end
	local pos = m.root.Position
	local to = flat(hero.root.Position - pos)
	local dir = to.Magnitude > 0.1 and to.Unit or flat(m.root.CFrame.LookVector).Unit
	if to.Magnitude <= m.spec.range then
		m.hum:MoveTo(pos)
		if now >= m.nextAttack then
			m.root.CFrame = CFrame.lookAt(pos, pos + dir)
			m.biteAt = Vector3.new(pos.X, m.floorY + 0.15, pos.Z) + dir * R.BITE_AHEAD
			disc(marks(m), m.biteAt, R.BITE_R + R.TOUCH)
			tools.windup(m, now, "bones", m.spec.windup)
		end
	else
		m.hum.WalkSpeed = m.spec.speed * (m.raging and 2 or 1)
		m.hum:MoveTo(hero.root.Position - dir * (m.spec.range - 1))
	end
end

return Gravedigger
