-- ModuleScript "City" -> ServerScriptService.Server.Trials
-- Как дерётся ходячий город (TrialRules.Monsters.City). Monsters.think отдаёт ему шаг мысли целиком, tools — общие приёмы
-- Monsters. Формы зон, залпы и выбор приёма — Shared.CityRules, картинка — CityFx.
-- Вверх летает только картинка: корень на сервере ходит по песку, поэтому m.immune не даёт его бить, пока город в воздухе.
-- Атрибуты для клиента: TakeOffAt, DownAt — взлёт и начало посадки; Immune; WaveAt, WaveSpot, WaveGap — кольцо топота;
-- VolleyAt, VolleySpots — залп ракет; RoarAt — ярость, купол треснул. Наводчики — модели CityDrone рядом с боссом.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local R = require(Shared:WaitForChild("CityRules"))

local City = {}

local ROOM = 8 -- ближе к герою не подходит
local ROAR = 2.6 -- клип ярости
local FURY_REST = 0.65
local AFTER = { punch = 2.05, stomp = 1.1, beam = R.BEAM_TIME + 0.8 } -- столько после удара доигрывает движение: кулак вязнет
local RED = Color3.fromRGB(230, 50, 40)
local BODY = 12 -- до края арены ракеты и герои не доходят на столько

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
	return holder
end

-- Клин на песке: от точки at вперёд, half — половина угла в радианах, from — с какого расстояния он начинается
local function slice(holder, at, radius, half, from)
	from = from or 0
	local inner = from * math.tan(half)
	local tall, wide = radius * math.cos(half) - from, radius * math.sin(half) - inner
	local list = {}
	if from > 0 then
		list[3] = mark(holder, Vector3.new(inner * 2, 0.2, tall), at * CFrame.new(0, 0, -from - tall / 2))
	end
	for i, s in ipairs({ -1, 1 }) do
		local cf = at * CFrame.fromMatrix(Vector3.new(s * (inner + wide / 2), 0, -from - tall / 2), Vector3.new(0, -s, 0), Vector3.new(0, 0, 1), Vector3.new(-s, 0, 0))
		list[i] = mark(holder, Vector3.new(0.2, tall, wide), cf, "WedgePart")
		list[i].Transparency = 0.82
	end
	return list
end

-- Сектор луча из клиньев, бледный, и яркая полоса там, где луч начнёт
local SLICES = 10
local function fan(holder, at)
	local half = math.rad(R.BEAM_FROM - R.BEAM_TO) / SLICES / 2
	local far = R.BEAM_R + R.TOUCH + 0.15 -- красное кончается там же, где удар; 0,15 — край из прямых кусков внутри дуги
	for i = 1, SLICES do
		slice(holder, at * CFrame.Angles(0, -math.rad(R.BEAM_TO) - (2 * i - 1) * half, 0), far, half)
	end
	local wide = R.BEAM_W + R.TOUCH * 0.6
	mark(holder, Vector3.new(wide, 0.24, far), at * CFrame.Angles(0, -math.rad(R.BEAM_FROM), 0) * CFrame.new(0, 0.05, -far / 2)).Transparency = 0.25
	mark(holder, Vector3.new(wide, 0.2, far), at * CFrame.Angles(0, -math.rad(R.BEAM_TO), 0) * CFrame.new(0, 0.03, -far / 2)).Transparency = 0.82 -- на краю луч шире своей середины
end

-- Разрывы кольца: видны с начала замаха и пока кольцо не пройдёт. Начинаются за кругом топота: внутри него бьёт и в разрыве.
-- Стрелки наружу — чтобы проход отличался не только цветом; тёмные: белые на светлом песке терялись (Studio, телефон)
local LANE_FROM, ARROWS = R.FOOT_R + 0.4, { 14, 22 }
local LANE, ARROW = Color3.fromRGB(40, 150, 255), Color3.fromRGB(12, 30, 84)
local function dropLanes(m)
	if m.lanes then
		m.lanes:Destroy()
		m.lanes = nil
	end
end

local function lanes(m, at, turn)
	dropLanes(m)
	m.lanes = marks(m)
	for g = 0, R.GAPS - 1 do
		local a = math.rad(turn + g * 360 / R.GAPS)
		local lane = CFrame.new(at + Vector3.new(0, 0.05, 0)) * CFrame.Angles(0, -a, 0)
		for _, p in pairs(slice(m.lanes, lane, R.WAVE_R, math.rad(R.GAP_HALF), LANE_FROM)) do
			p.Color, p.Transparency = LANE, 0.5
		end
		for _, r in ipairs(ARROWS) do
			for _, s in ipairs({ -1, 1 }) do
				local p = mark(m.lanes, Vector3.new(1.1, 0.2, 4.2), lane * CFrame.new(s * 1.35, 0.06, -r) * CFrame.Angles(0, s * math.rad(45), 0))
				p.Name, p.Color, p.Transparency, p.Material = "LaneArrow", ARROW, 0, Enum.Material.SmoothPlastic
			end
		end
	end
end

------------------------------------------------------------------
-- На земле
------------------------------------------------------------------
local function start(m, now, dir, move, tools)
	local spec, pos = m.spec, m.root.Position
	m.attacks += 1
	m.lastMove, m.move = move, move
	m.hum:MoveTo(pos)
	local floor = Vector3.new(pos.X, m.floorY + 0.15, pos.Z)
	local ground = CFrame.lookAt(floor, floor + dir)
	if move == "punch" then -- бьёт правым кулаком: сам отворачивается влево, кулак приходит прямо в героя
		ground *= CFrame.Angles(0, math.rad(R.FIST_TURN), 0)
	end
	m.root.CFrame = CFrame.lookAt(pos, pos + ground.LookVector)
	m.strikeAt = ground
	local holder = marks(m)
	m.telegraph = holder -- уберёт clearTelegraph
	if move == "punch" then
		m.slamAt = ground * Vector3.new(R.FIST_X, 0, R.FIST_Z)
		disc(holder, m.slamAt, R.FIST_R)
	elseif move == "stomp" then
		m.slamAt = ground * Vector3.new(R.FOOT_X, 0, R.FOOT_Z)
		disc(holder, m.slamAt, R.FOOT_R)
		m.gapTurn = math.random() * 360 / R.GAPS
		lanes(m, m.slamAt, m.gapTurn)
	else
		fan(holder, ground)
	end
	tools.windup(m, now, move, spec.windups[move])
end

local function slam(m, heroes, api, tools, at, radius, mult)
	local landed = {}
	for _, h in ipairs(heroes) do
		if tools.caught(h, function(p)
			return R.inCircle(p.X - at.X, p.Z - at.Z, radius)
		end) then
			landed[h.player] = tools.hit(m, h, m.spec.damage * mult, api, at) or nil
		end
	end
	api.broadcast(m.model, at, "slam")
	return landed
end

local function finish(m, now, heroes, api, tools)
	local spec, move = m.spec, m.move
	local srv = workspace:GetServerTimeNow()
	tools.show(m, "StrikeAt", srv)
	m.holdUntil = now + AFTER[move]
	m.nextAttack = m.holdUntil + spec.cooldown * (m.fury and FURY_REST or 1)
	if move == "beam" then
		m.beam = { from = now, seen = 0, hit = {} }
		return
	end
	tools.clear(m)
	if move == "punch" then
		slam(m, heroes, api, tools, m.slamAt, R.FIST_R, spec.punchMult)
		return
	end
	local landed = slam(m, heroes, api, tools, m.slamAt, R.FOOT_R, 1)
	local turn = m.gapTurn
	m.ring = { at = m.slamAt, from = now, seen = 0, hit = landed, due = {}, turn = turn }
	tools.show(m, "WaveSpot", m.slamAt)
	tools.show(m, "WaveGap", turn)
	tools.show(m, "WaveAt", srv)
	if m.fury then
		m.nextAttack = m.holdUntil -- после топота сразу следующий удар
	end
end

local function beam(m, now, heroes, api, tools)
	local b = m.beam
	local t = now - b.from
	for _, h in ipairs(heroes) do
		if not b.hit[h.player] and tools.caught(h, function(at)
			local p = m.strikeAt:PointToObjectSpace(at)
			return R.inBeam(p.X, p.Z, b.seen, t)
		end) then
			b.hit[h.player] = true -- один проход жжёт один раз
			tools.hit(m, h, m.spec.damage * m.spec.beamMult, api)
		end
	end
	b.seen = t
	if t >= R.BEAM_TIME then
		m.beam = nil
		tools.clear(m)
	end
end

local function ring(m, now, heroes, api, tools)
	local w = m.ring
	local t = now - w.from
	for _, h in ipairs(heroes) do
		local d = h.root.Position - w.at
		local up = h.root.Position.Y - 3 - m.floorY -- корень героя в 3 стадах над ногами
		local due = w.due[h.player]
		if due == nil then
			if not w.hit[h.player] and R.onWave(d.X, d.Z, up, w.turn, w.seen, t) then
				w.due[h.player] = t + R.jumpLate(h.player:GetNetworkPing()) -- на экране игрока герой мог уже прыгнуть или добежать до разрыва
			end
		elseif due and (up > R.WAVE_JUMP or R.inGap(d.X, d.Z, w.turn)) then
			w.due[h.player] = false -- дошло до сервера: кольцо героя миновало
		elseif due and t >= due then
			w.due[h.player] = false
			w.hit[h.player] = tools.hit(m, h, m.spec.damage * m.spec.waveMult, api, w.at) or nil
		end
	end
	w.seen = t
	if R.wave(t - R.JUMP_LATE_MAX) >= R.WAVE_R then -- и последний прыжок уже дошёл
		m.ring = nil
		dropLanes(m)
	end
end

------------------------------------------------------------------
-- Взлёт, залпы, посадка
------------------------------------------------------------------
local function centerOf(m)
	local c = m.center or m.root.Position
	return Vector3.new(c.X, m.floorY, c.Z)
end

-- Наводчик: невидимое тело с Humanoid (удар героя ищет цели по нему), рисует его CityFx
local function drones(m, api)
	m.drones = {}
	for i = 1, R.DRONES do
		local model = Instance.new("Model")
		model.Name = "CityDrone"
		local x, y, z = R.drone(i, 0)
		local p = mark(model, Vector3.new(5, 6, 5), CFrame.new(centerOf(m) + Vector3.new(x, y, z)))
		p.Name, p.Transparency, p.CanQuery, p.Material = "HumanoidRootPart", 1, true, Enum.Material.Plastic
		local hum = Instance.new("Humanoid")
		hum.RequiresNeck = false
		hum.MaxHealth, hum.Health = R.DRONE_HITS, R.DRONE_HITS
		hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		hum.Parent = model
		model.PrimaryPart = p
		model:SetAttribute("Index", i)
		model:SetAttribute("Center", centerOf(m))
		model:SetAttribute("From", workspace:GetServerTimeNow())
		model.Parent = m.folder
		local d = { model = model, part = p, left = R.DRONE_HITS }
		m.drones[i] = d
		if api.own then
			api.own(model, m, function() -- удар героя: сколько ещё осталось; nil — уже сбит
				if d.left <= 0 then
					return nil
				end
				d.left -= 1
				hum.Health = math.max(d.left, 0.01) -- не погибает сам: убираем мы
				model:SetAttribute("HitAt", workspace:GetServerTimeNow())
				if d.left == 0 then
					model:Destroy()
				end
				return d.left
			end)
		end
	end
end

local function dropDrones(m)
	for _, d in ipairs(m.drones or {}) do
		d.left = 0
		if d.model.Parent then
			d.model:Destroy()
		end
	end
	m.drones = nil
end

local function blind(m) -- оба наводчика сбиты
	for _, d in ipairs(m.drones or {}) do
		if d.left > 0 then
			return false
		end
	end
	return m.drones ~= nil
end

local function takeOff(m, now, hero, api, tools)
	m.flights = (m.flights or 0) + 1
	m.hum:MoveTo(m.root.Position)
	local pos, c, at = m.root.Position, centerOf(m), hero.root.Position
	local x, z = R.away(pos.X - c.X, pos.Z - c.Z, at.X - c.X, at.Z - c.Z)
	m.fly = { at = now, shot = 0, home = pos, away = Vector3.new(c.X + x, pos.Y, c.Z + z) }
	m.hum.AutoRotate = false -- отлетает спиной вперёд, лицом к герою
	m.immune = true
	tools.show(m, "Immune", true)
	tools.show(m, "DownAt", nil)
	tools.show(m, "TakeOffAt", workspace:GetServerTimeNow())
	drones(m, api)
end

local function volley(m, now, heroes, tools)
	local c = centerOf(m)
	local list = {}
	for i, h in ipairs(heroes) do
		local d = h.root.Position - c
		list[i] = { d.X, d.Z }
	end
	local spots = R.volley(list, m.fury, (m.leash or 45) - BODY / 2, math.random)
	local holder, text, places = marks(m), {}, {}
	for i, s in ipairs(spots) do
		local at = c + Vector3.new(s[1], 0.15 + i * 0.004, s[2]) -- круги рядом не мерцают
		places[i] = at
		disc(holder, at, R.ROCKET_R)
		text[i] = string.format("%.1f,%.1f", at.X, at.Z)
	end
	m.volley = { hitAt = now + R.ROCKET_WARN, holder = holder, spots = places }
	tools.show(m, "VolleySpots", table.concat(text, ";"))
	tools.show(m, "VolleyAt", workspace:GetServerTimeNow())
end

local function rockets(m, heroes, api, tools)
	local v = m.volley
	m.volley = nil
	v.holder:Destroy()
	for _, h in ipairs(heroes) do
		for _, at in ipairs(v.spots) do
			if tools.caught(h, function(p)
				return R.inCircle(p.X - at.X, p.Z - at.Z, R.ROCKET_R)
			end) then
				tools.hit(m, h, m.spec.damage * m.spec.rocketMult, api, at) -- из залпа попадает одна
				break
			end
		end
	end
end

-- Летит к точке так, чтобы оказаться там к сроку. Возвращает, сколько осталось стадов
local function glide(m, to, now, due)
	local left = flat(to - m.root.Position).Magnitude
	m.hum.WalkSpeed = left < 0.5 and 0 or math.clamp(left / math.max(due - now, 0.1), 6, 24)
	m.hum:MoveTo(to)
	return left
end

local function fly(m, now, heroes, api, tools)
	local f = m.fly
	local t = now - f.at
	for i, d in ipairs(m.drones or {}) do
		if d.left > 0 and d.part.Parent then
			local x, y, z = R.drone(i, t)
			d.part.CFrame = CFrame.new(centerOf(m) + Vector3.new(x, y, z))
		end
	end
	if m.volley and now >= m.volley.hitAt then
		rockets(m, heroes, api, tools)
	end
	if f.down then
		if not f.landed and now >= f.down + R.LAND_HIT then
			f.landed = true
			tools.clear(m)
			local pos = f.home -- там же, где стоял круг
			slam(m, heroes, api, tools, Vector3.new(pos.X, m.floorY, pos.Z), R.LAND_R, m.spec.landMult)
			m.immune = false
			tools.show(m, "Immune", nil)
			tools.stun(m, now, R.LAND - R.LAND_HIT + R.OVERHEAT)
			api.broadcast(m.model, pos, "stun")
		elseif now >= f.down + R.LAND + R.OVERHEAT + R.GETUP then
			m.fly = nil
			m.hum.AutoRotate = true
			m.nextAttack = now + 0.3
		end
		return
	end
	local volleys = blind(m) and f.shot < R.VOLLEYS and math.max(f.shot, R.VOLLEYS - 1) or R.VOLLEYS
	local finish_ = R.TAKEOFF + volleys * R.VOLLEY
	if m.raging then -- время вышло: новых залпов нет, сразу на посадку, иначе его нельзя добить
		f.quit = f.quit or math.max(t, R.TAKEOFF)
		volleys, finish_ = f.shot, math.min(finish_, f.quit + R.BACK_TIME)
	end
	if f.shot < volleys and t >= R.TAKEOFF + f.shot * R.VOLLEY then
		f.shot += 1
		volley(m, now, heroes, tools)
	end
	local left = 0
	if t >= finish_ - R.BACK_TIME then
		f.back = f.back or now + R.BACK_TIME
		left = glide(m, f.home, now, f.back)
	elseif t >= R.AWAY_FROM then
		glide(m, f.away, now, f.at + R.AWAY_FROM + R.AWAY_TIME)
	end
	if not m.telegraph and t >= finish_ - R.LAND_WARN then
		local pos = f.home
		m.telegraph = marks(m)
		disc(m.telegraph, Vector3.new(pos.X, m.floorY + 0.1, pos.Z), R.LAND_R)
	end
	if t >= finish_ and f.shot >= volleys and (left < 1.5 or now >= f.back + 1.5) then
		f.down = now
		m.root.CFrame = m.root.CFrame.Rotation + Vector3.new(f.home.X, m.root.Position.Y, f.home.Z) -- не долетел: садится всё равно в круг
		m.hum:MoveTo(m.root.Position)
		dropDrones(m)
		tools.show(m, "DownAt", workspace:GetServerTimeNow())
	end
end

function City.think(m, now, heroes, hero, api, tools)
	if m.ring then
		ring(m, now, heroes, api, tools)
	end
	if m.fly then
		return fly(m, now, heroes, api, tools)
	end
	if m.beam then
		return beam(m, now, heroes, api, tools)
	end
	if now < m.stunUntil then
		return
	end
	if not hero then
		m.hum:MoveTo(m.root.Position)
		tools.stopWindup(m)
		tools.clear(m)
		if not m.ring then
			dropLanes(m)
		end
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
	local share, flights = m.hum.Health / m.hum.MaxHealth, m.flights or 0
	if not m.raging then -- время вышло — уже не взлетает: иначе его нельзя было бы добить
		if not m.fury and share <= R.FLY_AT[2] then
			m.fury = true
			m.flights = math.max(flights, 1) -- первый взлёт пропустил: второй его заменит
			m.hum:MoveTo(m.root.Position)
			tools.show(m, "RoarAt", workspace:GetServerTimeNow())
			m.holdUntil = now + ROAR
			m.nextAttack = now + ROAR
			return
		elseif flights == 0 and share <= R.FLY_AT[1] or flights == 1 and m.fury then
			return takeOff(m, now, hero, api, tools)
		end
	end
	local to = flat(hero.root.Position - m.root.Position)
	local dir = to.Magnitude > 0.1 and to.Unit or flat(m.root.CFrame.LookVector).Unit
	if now >= m.nextAttack then
		local move = R.pick(to.Magnitude, m.attacks + 1, m.lastMove)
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

-- Город пал или бой кончился: метки и наводчики уходят вместе с ним
function City.clear(m)
	if m.volley then
		m.volley.holder:Destroy()
	end
	dropDrones(m)
	dropLanes(m)
	m.volley, m.ring, m.beam, m.fly = nil, nil, nil, nil
end

return City
