-- ModuleScript "BattleSim" -> ReplicatedStorage.Shared
-- Чистая логика матча без графики: карта с тремя линиями, драфт, автобой, бот.
-- Не использует Instance, поэтому её можно гонять и в Studio, и в консольном Luau (см. tests/sim.luau).
-- Графику рисует сервер через колбэки m.onSpawn, m.onShot, m.onKill, m.onLastStand.

local BattleSim = {}

function BattleSim.new(Config)
	local Map = Config.Map
	local Sim = {}

	-- Сторона 1 стоит слева (X < 0) и идёт в сторону +X, сторона 2 наоборот.
	local function fwd(side)
		return side == 1 and 1 or -1
	end

	local function baseX(side, dist)
		return -fwd(side) * dist
	end

	-- Z дороги линии в точке X: прямая в середине карты, у баз линии сходятся.
	function Sim.laneZ(lane, x)
		local off = Map.LaneOffset[lane]
		local ax = math.abs(x)
		local gz, gx = Map.GateZ[lane], Map.GateX[lane]
		if ax <= Map.LaneTurnX or gx <= Map.LaneTurnX then
			return (ax >= gx) and gz or off
		end
		if ax >= gx then
			return gz
		end
		local t = (ax - Map.LaneTurnX) / (gx - Map.LaneTurnX)
		return off + (gz - off) * t * t -- диагональ, которая становится круче у ворот
	end

	------------------------------------------------------------------
	-- Сущности
	------------------------------------------------------------------
	local function newEntity(m, e, size, round)
		e.size = size
		if round then
			local r = math.max(size[1], size[3]) / 2
			e.hx, e.hz = r, r
		else
			e.hx, e.hz = size[1] / 2, size[3] / 2
		end
		e.maxHp = e.hp
		e.cd = 0
		if m.onSpawn then
			m.onSpawn(e)
		end
		return e
	end

	local function centerDist(a, b)
		local dx, dz = b.x - a.x, b.z - a.z
		return math.sqrt(dx * dx + dz * dz)
	end

	-- Зазор между краями двух сущностей
	local function gap(a, b)
		local dx = math.max(math.abs(a.x - b.x) - a.hx - b.hx, 0)
		local dz = math.max(math.abs(a.z - b.z) - a.hz - b.hz, 0)
		return math.sqrt(dx * dx + dz * dz)
	end

	-- Внутри ли точка стен замка стороны side (замок-сота, та же формула, что в MapGeo.castleDist)
	local SIN60 = math.sin(math.rad(60))
	function Sim.inCastle(side, x, z)
		if (x < 0) ~= (side == 1) then
			return false
		end
		local u = Map.CastleX - math.abs(x)
		local d = math.max(math.abs(u), math.abs(u * 0.5 + z * SIN60), math.abs(u * 0.5 - z * SIN60))
		return d < Map.CastleApothem - 1
	end

	-- Ворота линии lane в замке стороны side: точка снаружи перед проёмом и точка внутри двора.
	-- Сквозь стену не ходят и не бьют: во двор попадают только через эти две точки.
	local function gatePoints(side, lane)
		local phi = math.rad((lane - 2) * 60)
		local nx, nz = fwd(side) * math.cos(phi), math.sin(phi) -- наружу от стены
		local gx, gz = -fwd(side) * Map.GateX[lane], Map.GateZ[lane]
		return gx + nx * 9, gz + nz * 9, gx - nx * 9, gz - nz * 9
	end

	function Sim.newMatch()
		return {
			units = {},
			buildings = {},
			towers = { {}, {} }, -- towers[side][lane] = { две внешние, две привратные }
			gateOpen = { {}, {} }, -- gateOpen[side][lane]
			gold = { 0, 0 },
			carry = { 0, 0 },
			bonus = { 0, 0 },
			lastArmy = { {}, {} },
			lastStandUsed = { false, false },
			lostBuildings = { 0, 0 },
			laneWinner = {},
			turn = 0,
		}
	end

	function Sim.buildBases(m)
		for side = 1, 2 do
			-- extra попадает в сущность до onSpawn: графике нужны тип и направление башни уже при постройке
			local function add(btype, x, z, lane, cfgName, extra)
				local cfg = Config.Buildings[cfgName or btype]
				local data = {
					kind = "building",
					btype = btype,
					name = cfg.name,
					side = side,
					lane = lane or 0,
					x = x,
					z = z,
					hp = cfg.hp * (m.buildingHpMult or 1),
					dmg = cfg.dmg or 0,
					range = cfg.range or 0,
					cooldown = cfg.cooldown or 1,
					layer = cfg.layer,
				}
				for k, v in pairs(extra or {}) do
					data[k] = v
				end
				local b = newEntity(m, data, cfg.size, false)
				table.insert(m.buildings, b)
				return b
			end
			for lane = 1, 3 do
				-- Внешняя пара: по обе стороны дороги недалеко от моста
				local list = {}
				local xo = baseX(side, Map.OuterTowerX)
				for _, e in ipairs({ -1, 1 }) do
					table.insert(list, add("Tower", xo, Sim.laneZ(lane, xo) + e * Map.TowerSide, lane))
				end
				-- Привратная пара: встроена в стену замка по бокам ворот линии, смотрит наружу от грани
				local f = fwd(side)
				local phi = math.rad((lane - 2) * 60)
				local nx, nz = f * math.cos(phi), math.sin(phi) -- наружу от стены
				local gx, gz = baseX(side, Map.GateX[lane]), Map.GateZ[lane]
				for _, e in ipairs({ -1, 1 }) do
					local t = add("Tower", gx + nx * Map.GateTowerOut - nz * e * Map.GateTowerSide,
						gz + nz * Map.GateTowerOut + nx * e * Map.GateTowerSide, lane, "GateTower",
						{ isGateTower = true, nx = nx, nz = nz })
					table.insert(list, t)
				end
				for i, t in ipairs(list) do
					t.slot = i
				end
				m.towers[side][lane] = list
			end
			add("Barracks", baseX(side, Map.BarracksX), Map.BarracksZ)
			m.citadel = m.citadel or {}
			m.citadel[side] = add("Citadel", baseX(side, Map.CitadelX), 0)
		end
	end

	local function spawnUnit(m, side, class, rank, lane, x, z, isMilitia, mult)
		local cls = Config.Classes[class]
		local rk = Config.Ranks[rank]
		local scale = 1 + Config.RankScale * (rank - 1)
		mult = mult or 1
		local u = newEntity(m, {
			kind = "unit",
			side = side,
			class = class,
			rank = rank,
			lane = lane,
			x = x,
			z = z,
			fx = fwd(side),
			fz = 0,
			hp = cls.hp * rk.mult * mult,
			dmg = cls.dmg * rk.mult * mult,
			range = cls.range,
			speed = cls.speed,
			cooldown = cls.cooldown,
			strongVs = cls.strongVs,
			buildingMult = cls.buildingMult,
			isMilitia = isMilitia or false,
		}, { cls.size[1] * scale, cls.size[2] * scale, cls.size[3] * scale }, true)
		table.insert(m.units, u)
		return u
	end

	-- Внутри линии строй собирается сам: ближний бой впереди, стрелки и осадные сзади.
	local function spawnArmy(m, side, army)
		for lane = 1, 3 do
			local front, back = {}, {}
			for _, it in ipairs(army) do
				if it.lane == lane then
					if Config.Classes[it.class].range <= 6 then
						table.insert(front, it)
					else
						table.insert(back, it)
					end
				end
			end
			for _, group in ipairs({ { front, Map.SpawnFrontX }, { back, Map.SpawnBackX } }) do
				local list, dist = group[1], group[2]
				-- Шеренги по четыре, чтобы строй помещался на дороге
				for i, it in ipairs(list) do
					local row = math.floor((i - 1) / 4)
					local inRow = math.min(4, #list - row * 4)
					local col = (i - 1) % 4 + 1
					local z = Map.LaneOffset[lane] + (col - (inRow + 1) / 2) * 3.6
					spawnUnit(m, side, it.class, it.rank, lane, baseX(side, dist + row * 5), z, false)
				end
			end
		end
	end

	local function spawnMilitia(m, side)
		for _, b in ipairs(m.buildings) do
			if b.side == side and b.btype == "Barracks" and b.hp > 0 then
				local count = Config.Buildings.Barracks.militia
				for i = 1, count do
					local z = (i - (count + 1) / 2) * 6
					spawnUnit(m, side, "Spear", 1, 0, baseX(side, Map.MilitiaX), z, true)
				end
			end
		end
	end

	------------------------------------------------------------------
	-- Бой
	------------------------------------------------------------------
	local function kill(m, e)
		e.hp = 0
		if m.onKill then
			m.onKill(e)
		end
		if e.kind == "building" then
			m.lostBuildings[e.side] += 1
			if e.btype == "Citadel" then
				local w = 3 - e.side
				-- Обе Цитадели пали в один шаг боя: это ничья, а не победа того, кто ходил вторым
				m.winner = (m.winner ~= nil and m.winner ~= w) and 0 or w
			elseif e.btype == "Tower" and not Sim.towerAlive(m, e.side, e.lane) then
				-- Все башни линии пали: ворота открываются
				m.gateOpen[e.side][e.lane] = true
				if m.onGateOpen then
					m.onGateOpen(e.side, e.lane)
				end
			end
		end
	end

	-- Первая живая башня линии (сначала внешние, потом привратные) или nil, если пали все
	function Sim.towerAlive(m, side, lane)
		local pair = m.towers[side][lane]
		if pair then
			for _, t in ipairs(pair) do
				if t.hp > 0 then
					return t
				end
			end
		end
		return nil
	end

	-- Доля оставшейся прочности башен линии, от 0 до 1
	function Sim.towerFraction(m, side, lane)
		local hp, maxHp = 0, 0
		for _, t in ipairs(m.towers[side][lane]) do
			hp += math.max(t.hp, 0)
			maxHp += t.maxHp
		end
		return hp / maxHp
	end

	local function lastStand(m, citadel)
		if m.onLastStand then
			m.onLastStand(citadel)
		end
		for _, u in ipairs(m.units) do
			if u.side ~= citadel.side and u.hp > 0 and gap(citadel, u) <= Config.LastStandRadius then
				u.hp -= Config.LastStandDamage
				if u.hp <= 0 then
					kill(m, u)
				end
			end
		end
	end

	local function applyDamage(m, attacker, target)
		if target.hp <= 0 then
			return
		end
		if m.onHit then
			m.onHit(attacker, target) -- для тестов правил
		end
		local d = attacker.dmg
		if attacker.kind == "unit" and m.banners and Config.Army then
			-- знаменосец рядом: свои бьют сильнее (сам знаменосец тоже)
			local B = Config.Army.banner
			for _, b in ipairs(m.banners) do
				if b.hp > 0 and b.side == attacker.side and centerDist(b, attacker) <= B.radius then
					d *= B.mult
					break
				end
			end
		end
		if target.kind == "building" then
			d *= (attacker.buildingMult or 1)
		else
			if attacker.strongVs and target.class == attacker.strongVs then
				d *= Config.CounterMult
			end
			if target.class == "Siege" and attacker.kind == "unit" then
				d *= Config.SiegeVulnerability
			end
		end

		target.hp -= d
		if target.hp <= 0 then
			kill(m, target)
			return
		end

		if target.btype == "Citadel"
			and not m.lastStandUsed[target.side]
			and target.hp < target.maxHp * Config.LastStandThreshold
		then
			m.lastStandUsed[target.side] = true
			lastStand(m, target)
		end
	end

	-- Цель юнита: враги на своей линии или любые враги рядом; затем башни своей линии (внешняя, внутренняя);
	-- затем казарма; затем Цитадель.
	-- Списки на один шаг симуляции: бойцы ближнего боя каждой стороны и передний край своей пехоты на линии.
	-- Строятся при первом обращении за шаг, порядок как в m.units, так что бой остаётся детерминированным.
	-- Без них каждый стрелок и каждая осада обходили бы весь список юнитов.
	local function tickCache(m)
		local c = m.tacticsCache
		if not c or c.tick ~= m.tick then
			c = { tick = m.tick, melee = { {}, {} }, front = { {}, {} } }
			for _, e in ipairs(m.units) do
				if e.hp > 0 and e.range <= 6 then
					table.insert(c.melee[e.side], e)
				end
			end
			m.tacticsCache = c
		end
		return c
	end

	-- Ближайший враг ближнего боя (не дальше reach по зазору) или nil
	local function nearestMelee(m, u, reach)
		local best, bestG = nil, reach
		for _, e in ipairs(tickCache(m).melee[3 - u.side]) do
			if e.hp > 0 then
				local g = gap(u, e)
				if g < bestG then
					best, bestG = e, g
				end
			end
		end
		return best, bestG
	end

	-- Насколько далеко вперёд (по направлению атаки стороны) ушёл передний ряд своей пехоты на линии юнита.
	-- Считается раз за шаг на линию.
	local function frontLine(m, u)
		local cache = tickCache(m).front[u.side]
		local v = cache[u.lane]
		if v == nil then
			local f = fwd(u.side)
			v = false
			for _, e in ipairs(m.units) do
				if e.side == u.side and e.hp > 0 and e.lane == u.lane and e.range <= 6 and not e.isMilitia then
					local x = f * e.x
					if v == false or x > v then
						v = x
					end
				end
			end
			cache[u.lane] = v
		end
		return v or nil
	end

	local function pickTarget(m, u)
		local enemySide = 3 - u.side
		local best, bestD = nil, math.huge

		for _, e in ipairs(m.units) do
			if e.side == enemySide and e.hp > 0 then
				local d = centerDist(u, e)
				local ok
				if u.isMilitia then
					-- ополчение защищает двор: выходит на врага, только когда тот прошёл ворота
					ok = d <= Config.MilitiaAggro and Sim.inCastle(u.side, e.x, e.z)
				else
					ok = (e.lane == u.lane and not e.isMilitia) or d <= Map.Aggro
					-- врага за стеной не достать, пока ворота своей линии закрыты
					if ok and Sim.inCastle(enemySide, e.x, e.z) and not Sim.inCastle(enemySide, u.x, u.z)
						and not m.gateOpen[enemySide][u.lane]
					then
						ok = false
					end
				end
				if ok and d < bestD then
					best, bestD = e, d
				end
			end
		end
		if best or u.isMilitia then
			return best
		end

		local tower = Sim.towerAlive(m, enemySide, u.lane)
		if tower then
			return tower
		end
		for layer = 2, 3 do
			for _, b in ipairs(m.buildings) do
				if b.side == enemySide and b.hp > 0 and b.layer == layer then
					local d = centerDist(u, b)
					if d < bestD then
						best, bestD = b, d
					end
				end
			end
			if best then
				return best
			end
		end
		return nil
	end

	local function laneCounts(m)
		local c = { { 0, 0, 0 }, { 0, 0, 0 } }
		local total = { 0, 0 }
		for _, u in ipairs(m.units) do
			if u.hp > 0 and not u.isMilitia then
				c[u.side][u.lane] += 1
				total[u.side] += 1
			end
		end
		return c, total
	end

	function Sim.startBattle(m, armies)
		m.units = {}
		m.lostBuildings = { 0, 0 }
		m.laneWinner = {}
		m.clashLoser = nil
		for side = 1, 2 do
			spawnArmy(m, side, armies[side])
			spawnMilitia(m, side)
		end
		m.battleArmies = armies
	end

	-- Один шаг боя. Возвращает true, когда бой закончен (кто-то победил или армий не осталось).
	function Sim.step(m, dt)
		-- Порядок обхода меняется каждый шаг, чтобы ни одна сторона не била первой всегда
		m.tick = (m.tick or 0) + 1
		local n = #m.units
		for k = 1, n do
			local u = m.units[(m.tick % 2 == 0) and k or (n + 1 - k)]
			if u.hp > 0 then
				u.cd -= dt
				local t = pickTarget(m, u)
				local enemySide = 3 - u.side
				if t and u.lane ~= 0 and Sim.inCastle(enemySide, t.x, t.z) and not Sim.inCastle(enemySide, u.x, u.z) then
					-- Цель во дворе, а юнит снаружи: сначала к воротам своей линии, потом сквозь проём.
					-- Пока он не внутри, атаковать нельзя.
					local ox, oz, ix, iz = gatePoints(enemySide, u.lane)
					local f = fwd(u.side)
					local tx, tz
					if u.throughGate then
						tx, tz = ix, iz
					else
						local dx, dz = ox - u.x, oz - u.z
						local far = math.sqrt(dx * dx + dz * dz)
						if far < 2.5 then
							u.throughGate = true
							tx, tz = ix, iz
						elseif far > 14 and f * u.x < Map.GateX[u.lane] - 8 then
							tx = u.x + f * 4
							tz = Sim.laneZ(u.lane, tx)
						else
							tx, tz = ox, oz
						end
					end
					local dx, dz = tx - u.x, tz - u.z
					local len = math.sqrt(dx * dx + dz * dz)
					if len > 0.001 then
						u.fx, u.fz = dx / len, dz / len
						local stepLen = math.min(u.speed * dt, len)
						u.x += u.fx * stepLen
						u.z += u.fz * stepLen
					end
				elseif t then
					local g = gap(u, t)
					local T = Config.Tactics
					local tactic = T and T.Enabled and not u.isMilitia
					local threat, tg = nil, math.huge
					if tactic and (u.class == "Archer" or u.class == "Siege") and u.cd > 0 and (u.kited or 0) < T.KiteBudget then
						threat, tg = nearestMelee(m, u, T.KiteDist)
					end
					if threat then
						-- враг вплотную, а выстрел ещё не готов: пятимся от него, лицом к нему
						local dx, dz = u.x - threat.x, u.z - threat.z
						local len = math.sqrt(dx * dx + dz * dz)
						if len > 0.001 then
							local stepLen = math.min(u.speed * T.KiteSpeed * dt, T.KiteBudget - (u.kited or 0))
							u.x += dx / len * stepLen
							u.z += dz / len * stepLen
							u.fx, u.fz = -dx / len, -dz / len
							u.kited = (u.kited or 0) + stepLen
						end
					elseif tactic and u.class == "Spear" and t.kind == "unit" and t.range <= 6 and t.class ~= "Spear"
						and g > u.range and g < T.SpearHold and (t.fightTick or -99) < m.tick - 3
					then
						-- стена копий: стоим и ждём, только поворачиваемся к врагу
						local dx, dz = t.x - u.x, t.z - u.z
						local len = math.sqrt(dx * dx + dz * dz)
						if len > 0.001 then
							u.fx, u.fz = dx / len, dz / len
						end
					elseif g > u.range then
						local f = fwd(u.side)
						local direct = u.lane == 0
							or centerDist(u, t) <= Map.Sight
							or f * u.x >= (Map.GateX[u.lane] or Map.WallX) - 4
						local tx, tz = t.x, t.z
						local stepLen = u.speed * dt
						if direct then
							stepLen = math.min(stepLen, g - u.range + 0.05)
						else
							tx = u.x + f * 4
							tz = Sim.laneZ(u.lane, tx)
						end
						if tactic and u.class == "Siege" then
							-- осадная машина идёт за своей пехотой, а не впереди неё
							local front = frontLine(m, u)
							if front then
								local f = fwd(u.side)
								stepLen = math.max(0, math.min(stepLen, front - T.SiegeBehind - f * u.x))
							end
						end
						local dx, dz = tx - u.x, tz - u.z
						local len = math.sqrt(dx * dx + dz * dz)
						if len > 0.001 then
							u.fx, u.fz = dx / len, dz / len
							u.x += u.fx * stepLen
							u.z += u.fz * stepLen
						end
					elseif u.cd <= 0 then
						u.cd = u.cooldown
						u.fightTick = m.tick
						if u.range > 6 and m.onShot then
							m.onShot(u, t)
						end
						applyDamage(m, u, t)
					end
				end
			end
		end

		-- Свои юниты не стоят друг в друге: мягко расталкиваем тех, кто сошёлся в одну точку
		local push = Config.SeparationSpeed * dt
		for i = 1, #m.units do
			local a = m.units[i]
			if a.hp > 0 then
				for j = i + 1, #m.units do
					local b = m.units[j]
					if b.hp > 0 and b.side == a.side then
						local need = (a.size[1] + b.size[1]) * 0.5
						local dx, dz = b.x - a.x, b.z - a.z
						local d = math.sqrt(dx * dx + dz * dz)
						if d < need then
							if d < 0.01 then
								-- точно в одной точке: разводим поперёк направления взгляда
								dx, dz, d = -a.fz, a.fx, 1
							end
							local s = math.min(push, (need - d) * 0.5) / d
							a.x -= dx * s
							a.z -= dz * s
							b.x += dx * s
							b.z += dz * s
						end
					end
				end
			end
		end

		for _, b in ipairs(m.buildings) do
			if b.hp > 0 and b.dmg > 0 then
				b.cd -= dt
				if b.cd <= 0 then
					local best, bestD = nil, math.huge
					for _, u in ipairs(m.units) do
						if u.side ~= b.side and u.hp > 0 then
							local d = gap(b, u)
							if d <= b.range and d < bestD then
								best, bestD = u, d
							end
						end
					end
					if best then
						b.cd = b.cooldown
						if m.onShot then
							m.onShot(b, best)
						end
						applyDamage(m, b, best)
					end
				end
			end
		end

		local c, total = laneCounts(m)
		for lane = 1, 3 do
			if not m.laneWinner[lane] then
				if c[1][lane] == 0 and c[2][lane] > 0 then
					m.laneWinner[lane] = 2
				elseif c[2][lane] == 0 and c[1][lane] > 0 then
					m.laneWinner[lane] = 1
				end
			end
		end
		return m.winner ~= nil or (total[1] == 0 and total[2] == 0)
	end

	-- Конец боя: юниты не переходят в следующий ход, считаем линии и бонусы камбэка.
	function Sim.endBattle(m)
		for _, u in ipairs(m.units) do
			if u.hp > 0 and m.onKill then
				m.onKill(u)
			end
		end
		m.units = {}
		m.lastArmy = m.battleArmies

		local wins = { 0, 0 }
		for lane = 1, 3 do
			local w = m.laneWinner[lane]
			if w then
				wins[w] += 1
			end
		end
		m.laneWins = wins
		if wins[1] > wins[2] then
			m.clashLoser = 2
		elseif wins[2] > wins[1] then
			m.clashLoser = 1
		end
		for side = 1, 2 do
			if m.clashLoser == side then
				m.bonus[side] += Config.LostClashBonus
			end
			m.bonus[side] += m.lostBuildings[side] * Config.LostBuildingBonus
		end
	end

	------------------------------------------------------------------
	-- Волны (режим «Главнокомандующий»): армия выходит из своих ворот каждые N секунд,
	-- бой не прерывается между волнами, выжившие идут дальше.
	------------------------------------------------------------------
	function Sim.startWar(m)
		m.units = {}
		m.banners = {}
		m.lostBuildings = { 0, 0 }
		m.laneWinner = {}
		m.clashLoser = nil
		for side = 1, 2 do
			Sim.refillMilitia(m, side)
		end
	end

	-- Ополчение казармы: если кого-то убили, к новому ходу оно пополняется (пока казарма стоит)
	function Sim.refillMilitia(m, side)
		local alive = 0
		for _, u in ipairs(m.units) do
			if u.side == side and u.isMilitia and u.hp > 0 then
				alive += 1
			end
		end
		for _, b in ipairs(m.buildings) do
			if b.side == side and b.btype == "Barracks" and b.hp > 0 then
				local count = Config.Buildings.Barracks.militia
				for i = alive + 1, count do
					local z = (i - (count + 1) / 2) * 6
					spawnUnit(m, side, "Spear", 1, 0, baseX(side, Map.MilitiaX), z, true)
				end
			end
		end
	end

	-- Сколько своих живых бойцов на линии (без ополчения)
	function Sim.aliveOnLane(m, side, lane)
		local n = 0
		for _, u in ipairs(m.units) do
			if u.side == side and u.lane == lane and u.hp > 0 and not u.isMilitia then
				n += 1
			end
		end
		return n
	end

	-- Волна выходит из своих ворот: колонна по двое, стрелки и осадные у стены, ближний бой впереди.
	-- wave — список { class, rank, lane, banner }; mult — сила армии; cap — предел живых на линию.
	-- Возвращает, сколько бойцов вышло.
	function Sim.spawnWave(m, side, wave, mult, cap)
		local spawned = 0
		m.banners = m.banners or {}
		for lane = 1, 3 do
			local room = (cap or math.huge) - Sim.aliveOnLane(m, side, lane)
			local back, front = {}, {}
			for _, it in ipairs(wave) do
				if it.lane == lane then
					if Config.Classes[it.class].range <= 6 then
						table.insert(front, it)
					else
						table.insert(back, it)
					end
				end
			end
			local order = {}
			for _, it in ipairs(back) do
				table.insert(order, it)
			end
			for _, it in ipairs(front) do
				table.insert(order, it)
			end
			local gx = Map.GateX[lane]
			for i, it in ipairs(order) do
				if i > room then
					break
				end
				local row = math.floor((i - 1) / 2)
				local col = (i - 1) % 2
				local x = baseX(side, gx - 10 - row * 4)
				local z = Sim.laneZ(lane, x) + (col - 0.5) * 3.6
				local u = spawnUnit(m, side, it.class, it.rank, lane, x, z, false, mult)
				if it.banner then
					u.banner = true
					table.insert(m.banners, u)
				end
				spawned += 1
			end
		end
		return spawned
	end

	-- Мёртвые убираются из списков, чтобы бой за 20 минут не копил тысячи тел
	function Sim.prune(m)
		local keep = {}
		for _, u in ipairs(m.units) do
			if u.hp > 0 then
				table.insert(keep, u)
			end
		end
		m.units = keep
		if m.banners then
			local b = {}
			for _, u in ipairs(m.banners) do
				if u.hp > 0 then
					table.insert(b, u)
				end
			end
			m.banners = b
		end
	end

	------------------------------------------------------------------
	-- Ходы и драфт
	------------------------------------------------------------------
	function Sim.beginTurn(m, turn)
		m.turn = turn
		for side = 1, 2 do
			m.gold[side] = math.min(m.carry[side], Config.CarryMax) + Config.Budget(turn) + m.bonus[side]
			m.bonus[side] = 0
		end
	end

	-- Проверка армии, присланной клиентом. Возвращает чистую армию и потраченное золото.
	function Sim.validateDraft(draft, gold, turn)
		local army, spent, legends = {}, 0, 0
		local perLane = { 0, 0, 0 }
		if type(draft) ~= "table" then
			return army, 0
		end
		for _, item in ipairs(draft) do
			if #army >= Config.ArmySlots then
				break
			end
			if type(item) == "table" then
				local cls = Config.Classes[item.class]
				local rank = Config.Ranks[item.rank]
				local lane = tonumber(item.lane)
				if cls and rank and (lane == 1 or lane == 2 or lane == 3) and rank.unlockTurn <= turn
					and perLane[lane] < Config.LaneSlots
				then
					local legendBlocked = rank.maxPerArmy and legends >= rank.maxPerArmy
					if not legendBlocked and spent + rank.cost <= gold then
						spent += rank.cost
						if rank.maxPerArmy then
							legends += 1
						end
						perLane[lane] += 1
						table.insert(army, { class = item.class, rank = item.rank, lane = lane })
					end
				end
			end
		end
		return army, spent
	end

	-- Кто бьёт данный класс
	local COUNTER_OF = { Spear = "Archer", Cavalry = "Spear", Archer = "Cavalry" }

	local function weightedLane(w)
		local sum = w[1] + w[2] + w[3]
		local r = math.random() * sum
		if r < w[1] then
			return 1
		elseif r < w[1] + w[2] then
			return 2
		end
		return 3
	end

	function Sim.botDraft(m, side)
		local enemy = 3 - side
		local gold = m.gold[side]
		local army, spent, legends = {}, 0, 0
		local perLane = { 0, 0, 0 }

		-- Наполовину контрит основной класс прошлой армии противника
		local favored = nil
		local counts = {}
		for _, it in ipairs(m.lastArmy[enemy]) do
			if it.class ~= "Siege" then
				counts[it.class] = (counts[it.class] or 0) + 1
			end
		end
		local bestCount = 0
		for _, class in ipairs(Config.ClassOrder) do
			local n = counts[class] or 0
			if n > bestCount then
				bestCount = n
				favored = COUNTER_OF[class]
			end
		end

		-- Веса линий: добивает слабую башню врага, прикрывает свою, иногда идёт ва-банк в одну линию
		local w = {}
		for lane = 1, 3 do
			local v = 0.5 + math.random() * 2
			local et, mt = Sim.towerFraction(m, enemy, lane), Sim.towerFraction(m, side, lane)
			if et <= 0 then
				v += 1
			elseif et < 0.5 then
				v += 1.5
			end
			if mt > 0 and mt < 0.5 then
				v += 1
			end
			w[lane] = v
		end
		if math.random() < 0.25 then
			local f = math.random(3)
			w[f] *= 4
		end

		for _ = 1, 50 do
			if #army >= Config.ArmySlots then
				break
			end
			local options = {}
			for r, rk in ipairs(Config.Ranks) do
				local blocked = rk.maxPerArmy and legends >= rk.maxPerArmy
				if rk.unlockTurn <= m.turn and spent + rk.cost <= gold and not blocked then
					table.insert(options, r)
				end
			end
			if #options == 0 then
				break
			end
			local r = options[#options]
			if math.random() < 0.4 then
				r = options[math.random(#options)]
			end
			local class
			if favored and math.random() < 0.5 then
				class = favored
			else
				class = Config.ClassOrder[math.random(#Config.ClassOrder)]
			end
			spent += Config.Ranks[r].cost
			if Config.Ranks[r].maxPerArmy then
				legends += 1
			end
			local lane = weightedLane(w)
			perLane[lane] += 1
			if perLane[lane] >= Config.LaneSlots then
				w[lane] = 0 -- линия заполнена
			end
			table.insert(army, { class = class, rank = r, lane = lane })
		end
		return army, spent
	end

	function Sim.setCarry(m, side, spent)
		m.carry[side] = m.gold[side] - spent
	end

	function Sim.buildingHp(m, side)
		local hp, maxHp = 0, 0
		for _, b in ipairs(m.buildings) do
			if b.side == side then
				hp += math.max(b.hp, 0)
				maxHp += b.maxHp
			end
		end
		return hp, maxHp
	end

	-- Если Цитадели устояли до конца, побеждает тот, у кого осталось больше прочности построек.
	function Sim.decideWinner(m)
		if not m.winner then
			local a = Sim.buildingHp(m, 1)
			local b = Sim.buildingHp(m, 2)
			if a > b then
				m.winner = 1
			elseif b > a then
				m.winner = 2
			else
				m.winner = 0
			end
		end
		return m.winner
	end

	return Sim
end

return BattleSim
