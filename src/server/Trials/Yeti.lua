-- ModuleScript "Yeti" -> ServerScriptService.Server.Trials
-- Как дерётся йети-рыбак (TrialRules.Monsters.Yeti). Monsters.think отдаёт ему шаг мысли целиком, tools — общие приёмы
-- Monsters. Формы зон и выбор приёма — Shared.YetiRules, движения — клипы BossLife, лёд, верёвка и рыбина — YetiFx.
-- Герою пишутся атрибуты SlowUntil и SlowMult (промок в трещине): скорость держит HeroCombat, снимает Gravedigger.release.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local R = require(Shared:WaitForChild("YetiRules"))

local Yeti = {}

local ROOM = 7.5 -- ближе к герою не подходит
local AFTER = { hook = 1.25, slap = 1.4, bite = 0.8, ["break"] = 1.4 } -- столько после удара доигрывает движение: бить его тогда
local AGAIN = 1.65 -- замах второй рыбины подряд
local RED, WATER, FROST = Color3.fromRGB(230, 50, 40), Color3.fromRGB(8, 34, 52), Color3.fromRGB(214, 236, 248)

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

-- Веер из клиньев: на кусок дуги две половины равнобедренного треугольника
local SLICES = 10
local function fan(m, at)
	local holder = marks(m)
	local half, r = math.rad(R.SLAP_HALF) / SLICES, R.SLAP_R + R.TOUCH
	local tall, wide = r * math.cos(half), r * math.sin(half)
	for i = 1, SLICES do
		local slice = at * CFrame.Angles(0, math.rad(R.SLAP_HALF) - (2 * i - 1) * half, 0)
		for _, s in ipairs({ -1, 1 }) do
			-- прямой угол клина (низ сзади) — в середине края куска: оттуда −Y к краю дуги, +Z от угла к середине
			local cf = slice * CFrame.fromMatrix(Vector3.new(s * wide / 2, 0, -tall / 2), Vector3.new(0, -s, 0), Vector3.new(0, 0, 1), Vector3.new(-s, 0, 0))
			mark(holder, Vector3.new(0.2, tall, wide), cf, "WedgePart")
		end
	end
end

-- Куски трещин от точки бура
local function strips(holder, at, list, grow, up)
	for _, c in ipairs(list) do
		local a, b = at + Vector3.new(c[1], up, c[2]), at + Vector3.new(c[3], up, c[4])
		mark(holder, Vector3.new(c[5] + grow, 0.2, (b - a).Magnitude + c[5] * 0.6), CFrame.lookAt((a + b) / 2, b))
	end
end

-- Герой ещё жив: павшему замедление не пишем, иначе оно достанется ему после возрождения
local function standing(h)
	local body = h.root.Parent
	local hum = body and body:FindFirstChildOfClass("Humanoid")
	return not hum or hum.Health > 0
end

local function aimed(m, hero, move, tools)
	local p = tools.ahead(m, hero, R.LEAD[move])
	return Vector3.new(p.X, m.floorY + 0.15, p.Z)
end

local function face(m, dir)
	local pos = m.root.Position
	m.root.CFrame = CFrame.lookAt(pos, pos + dir)
	local floor = Vector3.new(pos.X, m.floorY + 0.15, pos.Z)
	return CFrame.lookAt(floor, floor + dir)
end

-- Круг рыбины не дальше стен: подо льдом арены, а не под трибунами
local function onIce(m, p)
	local c = m.center or m.root.Position
	local d = flat(p - c)
	local far = R.EDGE - 1
	return d.Magnitude > far and Vector3.new(c.X, p.Y, c.Z) + d.Unit * far or p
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
	local to = aimed(m, hero, m.move, tools)
	local dir = flat(to - m.root.Position)
	if m.move == "bite" then
		to = onIce(m, to)
		local by = to - m.biteAt
		m.biteAt = to
		for _, p in ipairs(m.telegraph:GetChildren()) do
			p.CFrame += by
		end
		tools.show(m, "BiteSpot", to)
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

local function start(m, now, dir, hero, move, tools, seconds)
	m.attacks += 1
	m.lastMove, m.move = move, move
	m.locked, m.aimAt, m.aimed, m.pulled = false, now, hero.player, nil
	m.hum:MoveTo(m.root.Position)
	local to = aimed(m, hero, move, tools)
	local aim = flat(to - m.root.Position)
	m.strikeAt = face(m, move ~= "bite" and aim.Magnitude > 2 and aim.Unit or dir)
	if move == "hook" then
		mark(marks(m), Vector3.new((R.HOOK_HALF + R.TOUCH) * 2, 0.2, R.HOOK_FAR + R.TOUCH), m.strikeAt * CFrame.new(0, 0, -(R.HOOK_FAR + R.TOUCH) / 2))
	elseif move == "slap" then
		fan(m, m.strikeAt)
	else
		m.biteAt = onIce(m, to)
		local disc = mark(marks(m), Vector3.new(0.2, R.BITE_R * 2, R.BITE_R * 2), CFrame.new(m.biteAt) * CFrame.Angles(0, 0, math.rad(90)))
		disc.Shape, disc.Transparency = Enum.PartType.Cylinder, 0.7 -- пока тень плывёт, круг едва виден
		tools.show(m, "BiteSpot", m.biteAt)
	end
	tools.windup(m, now, move, seconds or m.spec.windups[move])
end

local function slap(m, heroes, api, tools)
	for _, h in ipairs(heroes) do
		if tools.caught(h, function(at)
			local p = m.strikeAt:PointToObjectSpace(at)
			return R.inSlap(p.X, p.Z)
		end) then
			tools.hit(m, h, m.spec.damage * m.spec.slapMult, api)
		end
	end
end

local function finish(m, now, heroes, hero, api, tools)
	local spec, move = m.spec, m.move
	tools.show(m, "StrikeAt", workspace:GetServerTimeNow())
	m.holdUntil = now + AFTER[move]
	m.nextAttack = m.holdUntil + spec.cooldown
	if move == "hook" then
		tools.clear(m)
		for _, h in ipairs(heroes) do
			if tools.caught(h, function(at)
				local p = m.strikeAt:PointToObjectSpace(at)
				return R.inHook(p.X, p.Z)
			end) then
				local to = flat(m.root.Position - h.root.Position) -- тащит к себе, но не вплотную
				local far = math.max(0, to.Magnitude - R.PULL_TO)
				local drag = far > 0.5 and { velocity = to.Unit * (far / R.PULL_TIME) + Vector3.new(0, 7, 0), time = R.PULL_TIME } or nil
				if tools.hit(m, h, spec.damage * spec.hookMult, api, nil, drag and "none" or "weak", drag) then
					m.pulled = true
					m.nextAttack = m.holdUntil
				end
			end
		end
	elseif move == "slap" then
		slap(m, heroes, api, tools)
		m.againAt = now + R.SLAP_AGAIN
	elseif move == "bite" then
		tools.clear(m)
		for _, h in ipairs(heroes) do
			if tools.caught(h, function(at)
				return R.inBite(at.X - m.biteAt.X, at.Z - m.biteAt.Z)
			end) then
				tools.hit(m, h, spec.damage * spec.biteMult, api, Vector3.new(m.biteAt.X, h.root.Position.Y, m.biteAt.Z), "strong")
			end
		end
		api.broadcast(m.model, m.biteAt, "slam")
		if m.cracked and not m.twice then -- лёд пробит: рыбина бьёт дважды подряд
			m.twice = true
			m.holdUntil = now + 0.35
			m.nextAttack = m.holdUntil
		else
			m.twice = nil
		end
	else
		local holder = m.telegraph
		m.telegraph = nil -- красные линии становятся водой
		if holder then
			holder:ClearAllChildren()
			strips(holder, m.drillAt, m.cracks, 0.7, -0.1)
			for _, p in ipairs(holder:GetChildren()) do
				p.Name, p.Material, p.Color, p.Transparency = "IceEdge", Enum.Material.Snow, FROST, 0
			end
			local n = #holder:GetChildren()
			strips(holder, m.drillAt, m.cracks, 0, -0.04)
			for i, p in ipairs(holder:GetChildren()) do
				if i > n then
					p.Name, p.Material, p.Color, p.Transparency, p.Reflectance = "IceWater", Enum.Material.SmoothPlastic, WATER, 0, 0.12
				end
			end
		end
		m.water = { holder = holder, at = m.drillAt, list = m.cracks, till = now + R.CRACK_LIFE, hit = {} }
		tools.show(m, "WaterTill", workspace:GetServerTimeNow() + R.CRACK_LIFE)
		api.broadcast(m.model, m.drillAt, "slam")
	end
end

-- Открытая вода: больно и вязко тому, кто в ней стоит. Перепрыгнуть можно
local function soak(m, now, heroes, api, tools)
	local w = m.water
	for _, h in ipairs(heroes) do
		if now >= (w.hit[h.player] or 0) and tools.caught(h, function(at)
			return R.onCrack(w.list, at.X - w.at.X, at.Z - w.at.Z, at.Y - 3 - m.floorY) -- корень героя в 3 стадах над ногами
		end) then
			w.hit[h.player] = now + R.CRACK_AGAIN
			if tools.hit(m, h, m.spec.damage * m.spec.waterMult, api, nil, "none") and standing(h) then
				h.player:SetAttribute("SlowMult", R.SLOW)
				h.player:SetAttribute("SlowUntil", workspace:GetServerTimeNow() + R.SLOW_TIME)
			end
		end
	end
	if now >= w.till then
		if w.holder then
			w.holder:Destroy()
		end
		m.water = nil
	end
end

local function drill(m, now, dir, tools)
	m.cracked, m.move, m.pulled = true, "break", nil
	m.attacks += 1
	m.hum:MoveTo(m.root.Position)
	m.strikeAt = face(m, dir)
	m.drillAt = m.strikeAt * Vector3.new(R.DRILL_X, 0, R.DRILL_Z)
	local c = (m.center or m.root.Position) - m.drillAt
	m.cracks = R.cracks(c.X, c.Z, math.atan2(dir.Z, dir.X) + math.pi / R.RAYS) -- прямо на героя трещина не бежит
	strips(marks(m), m.drillAt, m.cracks, 0, 0)
	tools.windup(m, now, "break", m.spec.windups["break"])
end

function Yeti.think(m, now, heroes, hero, api, tools)
	if m.water then
		soak(m, now, heroes, api, tools)
	end
	if m.againAt and now >= m.againAt then -- вторая оплеуха тем же веером
		m.againAt = nil
		slap(m, heroes, api, tools)
		tools.show(m, "SlapAt", workspace:GetServerTimeNow())
		tools.clear(m)
	end
	if now < m.stunUntil then
		return
	end
	if not hero then
		m.hum:MoveTo(m.root.Position)
		m.againAt = nil
		tools.stopWindup(m)
		tools.clear(m)
		return
	end
	if m.windupUntil then
		if now >= m.windupUntil then
			tools.stopWindup(m)
			finish(m, now, heroes, hero, api, tools)
		elseif m.move ~= "break" then
			follow(m, now, hero, tools)
		end
		return
	end
	if now < (m.holdUntil or 0) then
		return
	end
	local to = flat(hero.root.Position - m.root.Position)
	local dir = to.Magnitude > 0.1 and to.Unit or flat(m.root.CFrame.LookVector).Unit
	if not m.cracked and not m.raging and m.hum.Health <= m.hum.MaxHealth * R.BREAK_AT then
		return drill(m, now, dir, tools)
	end
	if now >= m.nextAttack then
		if m.twice then
			return start(m, now, dir, hero, "bite", tools, AGAIN)
		end
		local move = R.pick(to.Magnitude, m.attacks + 1, m.lastMove, m.pulled)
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

-- Йети пал или бой кончился: вода закрывается
function Yeti.clear(m)
	if m.water and m.water.holder then
		m.water.holder:Destroy()
	end
	m.water, m.againAt = nil, nil
end

return Yeti
