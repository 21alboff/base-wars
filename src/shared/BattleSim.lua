-- ModuleScript "BattleSim" -> ReplicatedStorage.Shared
-- Чистая логика матча без графики: карта с тремя линиями, постройки, волны армии, автобой.
-- Не использует Instance, поэтому её можно гонять и в Studio, и в консольном Luau (см. tests/rules.luau, tests/army.luau, tests/lanes.luau).
-- Графику рисует сервер через колбэки m.onSpawn, m.onShot, m.onKill, m.onLastStand.

local BattleSim = {}

function BattleSim.new(Config)
	local Map = Config.Map
	local keepOnBridges -- ниже, перед Sim.step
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

	-- Где бойца видно. В бою он — точка и может пройти ворота у самого косяка, а крупный всадник при этом шёл телом
	-- сквозь стену (отчёт dot 325). Поэтому в проёме показываем его ближе к середине: гиганта точно по центру, он шире
	-- проёма. От стены в 14 стадов к 5 сдвиг плавно нарастает. На сам бой не влияет
	local GIANT_HALF = 6.2
	-- Точка (x, z) в осях ворот, через которые идёт боец: t — вдоль стены от середины проёма, n — от стены, и сама нормаль
	local function atGate(u, x, z)
		local side = 3 - u.side
		local phi = math.rad((u.lane - 2) * 60)
		local nx, nz = fwd(side) * math.cos(phi), math.sin(phi)
		local dx, dz = x + fwd(side) * Map.GateX[u.lane], z - Map.GateZ[u.lane]
		return dz * nx - dx * nz, math.abs(dx * nx + dz * nz), nx, nz
	end
	function Sim.viewPoint(u)
		if not u.throughGate then
			return u.x, u.z
		end
		local t, n, nx, nz = atGate(u, u.x, u.z)
		if n >= 14 then
			return u.x, u.z
		end
		local half = (u.class == "Cavalry" and u.look == 3) and GIANT_HALF or u.size[1] / 2 + 0.5
		local limit = math.max(0, Map.GateWidth / 2 - half) + math.max(0, n - 5) / 9 * 12
		local shift = math.clamp(t, -limit, limit) - t
		return u.x - nz * shift, u.z + nx * shift
	end

	-- Стоит ли между точками закрытая стена замка: одна точка во дворе, другая снаружи, ворота линии закрыты.
	-- Так нельзя ни ударить, ни вытолкнуть сквозь стену (отчёт тестера 25: защитник Рога бил через стену).
	-- Открытые ворота пропускают только через сам проём (GateWidth), а не сквозь соседний сплошной участок
	-- (отчёт dot 26: при открытых воротах удар и толчок проходили сквозь стену рядом).
	local function atOpenGate(m, s, cx, cz)
		for l = 1, 3 do
			if m.gateOpen[s][l] then
				local gx, gz = -fwd(s) * Map.GateX[l], Map.GateZ[l]
				local dx, dz = cx - gx, cz - gz
				if dx * dx + dz * dz <= (Map.GateWidth / 2 + 1) ^ 2 then
					return true
				end
			end
		end
		return false
	end

	-- Точное пересечение отрезка с замком: сота — это три полосы |ось| < R, отрезок обрезается каждой.
	-- Возвращает доли отрезка, на которых он входит в замок и выходит из него, или nil, если не задевает,
	-- и пересекает ли он при этом стену на входе и на выходе. Начало или конец ровно на грани — тоже
	-- пересечение (отчёт dot 117), иначе стену можно пройти в два шага: до грани и от неё.
	-- Ловит и короткий срез угла (отчёты dot 103 и 109), и любую длину без проб по точкам.
	local WALL_R = Map.CastleApothem - 1
	local function clipCastle(s, ax, az, bx, bz)
		local f = fwd(s)
		-- u — от центра замка вперёд, к врагу; у обеих сторон замок зеркален по X
		local ua, ub = Map.CastleX + f * ax, Map.CastleX + f * bx
		if (ua >= WALL_R and ub >= WALL_R) or (ua <= -WALL_R and ub <= -WALL_R) then
			return nil -- весь отрезок по одну сторону замка: так отсекается почти всё поле
		end
		local t0, t1 = 0, 1
		local enters, leaves = false, false
		for axis = 1, 3 do
			local pa, pb
			if axis == 1 then
				pa, pb = ua, ub
			elseif axis == 2 then
				pa, pb = ua * 0.5 + az * SIN60, ub * 0.5 + bz * SIN60
			else
				pa, pb = ua * 0.5 - az * SIN60, ub * 0.5 - bz * SIN60
			end
			local d = pb - pa
			if d == 0 then
				if pa >= WALL_R or pa <= -WALL_R then
					return nil
				end
			else
				local near, far = (-WALL_R - pa) / d, (WALL_R - pa) / d
				if near > far then
					near, far = far, near
				end
				enters = enters or near >= 0
				leaves = leaves or far <= 1
				t0, t1 = math.max(t0, near), math.min(t1, far)
				if t0 >= t1 then
					return nil
				end
			end
		end
		return t0, t1, enters, leaves
	end

	-- Каждый проход сквозь стену (вход и выход) должен попадать в проём открытых ворот
	function Sim.walled(m, lane, ax, az, bx, bz)
		for s = 1, 2 do
			local t0, t1, enters, leaves = clipCastle(s, ax, az, bx, bz)
			if t0 then
				if enters and not atOpenGate(m, s, ax + (bx - ax) * t0, az + (bz - az) * t0) then
					return true
				end
				if leaves and not atOpenGate(m, s, ax + (bx - ax) * t1, az + (bz - az) * t1) then
					return true
				end
			end
		end
		return false
	end

	-- Накопилось ли время на шаг боя. Допуск нужен из-за дробей: 1,5 с по 0,1 без него давали 14 шагов, а не 15,
	-- и последний уходил в новую волну (отчёт dot 112).
	function Sim.stepDue(acc, dt)
		return acc >= dt - 1e-6
	end

	function Sim.newMatch()
		return {
			units = {},
			buildings = {},
			towers = { {}, {} }, -- towers[side][lane] = { две внешние, две привратные }
			gateOpen = { {}, {} }, -- gateOpen[side][lane]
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

	local function spawnUnit(m, side, class, rank, lane, x, z, isMilitia, mult, siege, look)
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
			buildingMult = cls.buildingMult * (siege or 1),
			isMilitia = isMilitia or false,
			look = look, -- облик для графики (Army.look), на бой не влияет
		}, { cls.size[1] * scale, cls.size[2] * scale, cls.size[3] * scale }, true)
		table.insert(m.units, u)
		return u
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

	-- Во сколько раз бойцы стороны mine бьют бойцов стороны theirs. Очки урона усиливают удар, очки прочности врага
	-- его гасят, но только столько, сколько у нападающего очков урона: прочность против армии без урона
	-- ничего не даёт. Поэтому её поднимают в ответ. m.scales = { шкалы стороны 1, шкалы стороны 2 } (Army.scales).
	function Sim.edge(mine, theirs)
		local S = Config.Army.scales
		return (1 + S.damage * mine.damage) / (1 + S.armor * math.min(theirs.armor, mine.damage))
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

	-- Во сколько раз сильнее бьют бойцы на этом ходу (Config.Army.berserk); nil — берсерк ещё не начался
	function Sim.berserk(turn, vsBuilding)
		local B = Config.Army and Config.Army.berserk
		if not B or not turn or turn < B.from then
			return nil
		end
		return 1 + (turn - B.from + 1) * (vsBuilding and B.building or B.unit)
	end

	local function applyDamage(m, attacker, target, hooked)
		if target.hp <= 0 then
			return
		end
		if m.onHit and not hooked then
			m.onHit(attacker, target) -- для тестов правил
		end
		local d = attacker.dmg
		local LD = Config.LaneDefense
		local now = m.now or 0
		-- упавшее знамя героя: армия этой стороны какое-то время бьёт слабее
		local weak = m.weak and m.weak[attacker.side]
		if attacker.kind == "unit" and weak and now < weak.untilT then
			d *= weak.mult
		end
		-- затянувшийся матч: войска обеих сторон впадают в берсерк
		if attacker.kind == "unit" and Sim.berserk(m.turn) then
			local spread = Config.Army.berserk.spread or 0
			d *= Sim.berserk(m.turn, target.kind == "building") * (1 + ((m.berserkRng or math.random)() * 2 - 1) * spread)
		end
		-- Рог последнего рубежа: башни всех линий бьют сильнее
		if attacker.btype == "Tower" and Sim.hornOn(m, attacker.side) then
			d *= LD and LD.horn.towerMult or 1
		end
		-- укреплённая героем башня получает меньше урона
		if target.fortifyUntil and now < target.fortifyUntil and LD then
			d *= 1 - LD.fortify.reduce
		end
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
			local mine = attacker.kind == "unit" and m.scales and m.scales[attacker.side]
			if mine then
				d *= 1 + Config.Army.scales.building * mine.building
			end
		else
			if attacker.strongVs and target.class == attacker.strongVs then
				d *= Config.CounterMult
			end
			if attacker.kind == "unit" and m.scales then
				d *= Sim.edge(m.scales[attacker.side], m.scales[target.side])
			end
			if target.class == "Siege" and attacker.kind == "unit" then
				d *= Config.SiegeVulnerability
			end
		end

		-- Разброс урона: одинаковые армии не всегда кончают бой одинаково (m.rng задаёт симуляция баланса; на сервере разброса нет)
		local spread = Config.DamageSpread
		if spread and spread > 0 and m.rng then
			d *= 1 + (m.rng() * 2 - 1) * spread
		end

		-- Цитадель не падает за пару ударов (уровень армии, знамёна и берсерк перемножаются): общий запас урона бойцов
		-- не больше burst её прочности, пополняется так, что с целой до нуля проходит не меньше seconds секунд
		local F = Config.Army and Config.Army.citadelFall
		if F and target.btype == "Citadel" and attacker.kind == "unit" then
			local since = now - (target.siegeAt or now)
			local room = math.min(F.burst, (target.siegeRoom or F.burst) + since * (1 - F.burst) / F.seconds)
			d = math.min(d, room * target.maxHp)
			target.siegeRoom, target.siegeAt = room - d / target.maxHp, now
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
				if u.guard then
					-- защитник Рога: бьёт тех, кто подошёл к его месту у ворот
					local gx, gz = e.x - u.guard.x, e.z - u.guard.z
					ok = math.sqrt(gx * gx + gz * gz) <= u.guard.radius
				elseif u.isMilitia then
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
				-- и никого — сквозь закрытую стену (защитник Рога у ворот, лучник во дворе)
				if ok and d < bestD and Sim.walled(m, u.lane, u.x, u.z, e.x, e.z) then
					ok = false
				end
				if ok and d < bestD then
					best, bestD = e, d
				end
			end
		end
		if best or u.isMilitia or u.guard then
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

	-- Один шаг боя. Возвращает true, когда бой закончен (кто-то победил или армий не осталось).
	-- Мост шириной 18 (MapGeo.bridgeWidth): настил только при смещении от оси линии меньше 9.
	-- Толчки и расталкивание не уводят бойца над рекой дальше BRIDGE_HALF, иначе в Roblox он падает в воду.
	local BRIDGE_HALF = 7
	local function riverX(z)
		return 9 * math.sin(z / 34) + 4 * math.sin(z / 13 + 1.3) -- как MapGeo.riverX
	end
	local function clampToBridge(u)
		if u.hp > 0 and u.lane and math.abs(u.x) <= Map.LaneTurnX then
			local off = Map.LaneOffset[u.lane]
			if math.abs(u.x - riverX(off)) < Map.RiverHalf + 16 then
				u.z = math.clamp(u.z, off - BRIDGE_HALF, off + BRIDGE_HALF)
			end
		end
	end
	Sim.clampToBridge = clampToBridge
	function keepOnBridges(m)
		for _, u in ipairs(m.units) do
			clampToBridge(u)
		end
	end

	function Sim.step(m, dt)
		-- Порядок обхода меняется каждый шаг, чтобы ни одна сторона не била первой всегда
		m.tick = (m.tick or 0) + 1
		m.now = (m.now or 0) + dt
		local n = #m.units
		-- Удары юнитов за шаг копятся и применяются после хода всех: бой одновременный,
		-- и тот, кто стоит раньше в списке, не успевает убить врага до его удара (иначе синие выигрывали зеркальные матчи)
		local hits = {}
		-- Движения тоже одновременные: каждый выбирает цель и шаг по полю на начало шага, а новые
		-- позиции применяются после хода всех. Иначе следующий в списке видел уже сдвинутых бойцов,
		-- и зеркальные армии расходились (отчёт dot 55: синие выигрывали тест армии 15:5)
		local moves = {}
		for k = 1, n do
			local u = m.units[(m.tick % 2 == 0) and k or (n + 1 - k)]
			if u.hp > 0 then
				local ox, oz = u.x, u.z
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
						-- удар засчитан там, где стояли бойцы в момент замаха; урон придёт в конце шага
						if m.onHit and t.hp > 0 then
							m.onHit(u, t)
						end
						table.insert(hits, u)
						table.insert(hits, t)
					end
				elseif u.guard then
					-- врагов рядом нет: защитник возвращается на своё место у ворот
					local dx, dz = u.guard.x - u.x, u.guard.z - u.z
					local len = math.sqrt(dx * dx + dz * dz)
					if len > 1 then
						u.fx, u.fz = dx / len, dz / len
						local stepLen = math.min(u.speed * dt, len)
						u.x += u.fx * stepLen
						u.z += u.fz * stepLen
					end
				end
				if u.x ~= ox or u.z ~= oz then
					table.insert(moves, { u, u.x, u.z })
					u.x, u.z = ox, oz
				end
			end
		end
		for _, mv in ipairs(moves) do
			mv[1].x, mv[1].z = mv[2], mv[3]
		end

		for i = 1, #hits, 2 do
			applyDamage(m, hits[i], hits[i + 1], true)
		end

		-- Свои юниты не стоят друг в друге: мягко расталкиваем тех, кто сошёлся в одну точку
		local push = Config.SeparationSpeed * dt
		local from = {}
		for i, u in ipairs(m.units) do
			from[i] = { u.x, u.z }
		end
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
								-- (зеркально для красных, чтобы стороны были равны)
								local f = fwd(a.side)
								dx, dz, d = -a.fz * f, a.fx * f, 1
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
		-- толкучка у стены замка не вдавливает крайнего бойца в стену (отчёт dot 172)
		for i, u in ipairs(m.units) do
			local x, z = from[i][1], from[i][2]
			if u.x ~= x or u.z ~= z then
				if Sim.walled(m, u.lane, x, z, u.x, u.z) then
					u.x, u.z = x, z
				else
					Sim.keepOut(m, u, x, z)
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
		keepOnBridges(m)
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

	-- Конец матча: выжившие уходят с поля
	function Sim.endBattle(m)
		for _, u in ipairs(m.units) do
			if u.hp > 0 and m.onKill then
				m.onKill(u)
			end
		end
		m.units = {}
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

	-- Сколько своих живых бойцов на линии (без ополчения и защитников Рога: они стоят у ворот и волне не мешают)
	function Sim.aliveOnLane(m, side, lane)
		local n = 0
		for _, u in ipairs(m.units) do
			if u.side == side and u.lane == lane and u.hp > 0 and not u.isMilitia and not u.guard then
				n += 1
			end
		end
		return n
	end

	-- Волна выходит из своих ворот: колонна по двое, стрелки и осадные у стены, ближний бой впереди.
	-- wave — список { class, rank, lane, look, banner, fresh } (Army.wave); mult — сила армии; cap — предел живых на линию.
	-- Возвращает, сколько бойцов вышло.
	function Sim.spawnWave(m, side, wave, mult, cap, siege)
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
				local u = spawnUnit(m, side, it.class, it.rank, lane, x, z, false, mult, siege, it.look)
				u.fresh = it.fresh
				u.wave = true -- вышел с волной, а не ополченец и не защитник Рога (ArmyAdvice.arrived)
				if it.banner then
					u.banner = true
					table.insert(m.banners, u)
				end
				spawned += 1
			end
		end
		return spawned
	end

	------------------------------------------------------------------
	-- Герой на линии: удар по солдату, толчок, пушка, укрепление, знамя, Рог
	------------------------------------------------------------------
	-- Урон от героя или пушки по солдату или постройке. Возвращает, сколько снято.
	function Sim.hurt(m, target, amount)
		if target.hp <= 0 or amount <= 0 then
			return 0
		end
		local dealt = math.min(amount, target.hp)
		target.hp -= amount
		if target.hp <= 0 then
			kill(m, target)
		end
		return dealt
	end

	-- Живые солдаты стороны side в круге (по полю боя, высота не важна)
	-- seen — мерить до места, где бойца видно (удары героя), а не до точки боя
	function Sim.unitsNear(m, side, x, z, radius, seen)
		local list = {}
		for _, u in ipairs(m.units) do
			if u.side == side and u.hp > 0 then
				local ux, uz = u.x, u.z
				if seen then
					ux, uz = Sim.viewPoint(u)
				end
				local dx, dz = ux - x, uz - z
				if math.sqrt(dx * dx + dz * dz) <= radius + u.size[1] * 0.5 then
					table.insert(list, u)
				end
			end
		end
		return list
	end

	-- Третий удар серии героя отталкивает группу солдат. x, z — видимое место задетого, и соседей ищем по видимому:
	-- в проёме ворот оно отличается от боевого (отчёт dot 349)
	function Sim.pushUnits(m, side, x, z, radius, dirX, dirZ, dist)
		for _, u in ipairs(Sim.unitsNear(m, side, x, z, radius, true)) do
			Sim.pushUnit(m, u, dirX, dirZ, dist)
		end
	end

	-- Толкучка не вдавливает бойца в стоящую постройку: он скользит вдоль её края (отчёт dot 404).
	-- x, z — где он стоял до сдвига. Кто уже касался края внутри, глубже не уходит.
	function Sim.keepOut(m, u, x, z)
		for _, b in ipairs(m.buildings) do
			if b.hp > 0 then
				local hx, hz = b.hx + u.hx, b.hz + u.hz
				if math.abs(u.x - b.x) < hx and math.abs(u.z - b.z) < hz then
					local inX, inZ = hx - math.abs(x - b.x), hz - math.abs(z - b.z) -- насколько он был внутри; не больше 0 — снаружи
					if inX <= inZ then
						if hx - math.abs(u.x - b.x) > math.max(inX, 0) then
							u.x = inX > 0 and x or b.x + (x < b.x and -hx or hx)
						end
					elseif hz - math.abs(u.z - b.z) > math.max(inZ, 0) then
						u.z = inZ > 0 and z or b.z + (z < b.z and -hz or hz)
					end
				end
			end
		end
	end

	-- Какую долю толчка (nx, nz) боец пролетит до стоящей постройки: 1 — путь свободен. Кто уже касается её краем,
	-- того толкает только наружу. Иначе толчок ставил бойца в середину башни (отчёт dot 392)
	local function pushRoom(m, u, nx, nz)
		local room = 1
		for _, b in ipairs(m.buildings) do
			if b.hp > 0 then
				local dx, dz = nx - u.x, nz - u.z
				local px, pz = u.x - b.x, u.z - b.z
				local hx, hz = b.hx + u.hx, b.hz + u.hz
				if math.abs(px) < hx and math.abs(pz) < hz then
					if px * dx + pz * dz < 0 then
						return 0
					end
				else
					local t0, t1 = 0, 1
					for _, axis in ipairs({ { px, dx, hx }, { pz, dz, hz } }) do
						local p, d, h = axis[1], axis[2], axis[3]
						if math.abs(d) < 1e-9 then
							if math.abs(p) >= h then
								t1 = -1
							end
						else
							local a, c = (-h - p) / d, (h - p) / d
							t0, t1 = math.max(t0, math.min(a, c)), math.min(t1, math.max(a, c))
						end
					end
					if t0 < t1 then
						room = math.min(room, t0)
					end
				end
			end
		end
		return room
	end

	-- Толчок одного бойца
	function Sim.pushUnit(m, u, dirX, dirZ, dist)
		local len = math.sqrt(dirX * dirX + dirZ * dirZ)
		if len < 0.001 then
			return
		end
		-- толчок упирается в стену: если по пути закрытая стена, боец остаётся на своей стороне
		local nx, nz = u.x + dirX / len * dist, u.z + dirZ / len * dist
		if u.throughGate then -- в проёме толчок не вбивает бойца в косяк: вбок не дальше края проёма (отчёт dot 337)
			local t, n, ax, az = atGate(u, nx, nz)
			if n < 14 then
				local was = math.abs((atGate(u, u.x, u.z)))
				local limit = math.max(was, Map.GateWidth / 2 - u.size[1] / 2 + math.max(0, n - 5) / 9 * 12)
				local shift = math.clamp(t, -limit, limit) - t
				nx, nz = nx - az * shift, nz + ax * shift
			end
		end
		if not Sim.walled(m, u.lane, u.x, u.z, nx, nz) then
			local room = pushRoom(m, u, nx, nz)
			u.x, u.z = u.x + (nx - u.x) * room, u.z + (nz - u.z) * room
			Sim.clampToBridge(u) -- толчок не выносит за край моста даже на один шаг
		end
	end

	-- Пушка: куда бить — солдат, вокруг которого больше всего врагов. nil, если в досягаемости никого.
	function Sim.cannonTarget(m, side, x, z, range, radius)
		local best, bestN = nil, 0
		local enemies = Sim.unitsNear(m, 3 - side, x, z, range)
		for _, u in ipairs(enemies) do
			local n = #Sim.unitsNear(m, 3 - side, u.x, u.z, radius)
			if n > bestN then
				best, bestN = u, n
			end
		end
		return best
	end

	-- Выстрел пушки по кругу. Возвращает, скольких задело.
	function Sim.cannonShot(m, side, x, z, radius, damage)
		local hit = 0
		for _, u in ipairs(Sim.unitsNear(m, 3 - side, x, z, radius)) do
			Sim.hurt(m, u, damage)
			hit += 1
		end
		return hit
	end

	function Sim.fortify(m, tower, duration)
		tower.fortifyUntil = (m.now or 0) + duration
	end

	function Sim.weaken(m, side, duration, mult)
		m.weak = m.weak or {}
		m.weak[side] = { untilT = (m.now or 0) + duration, mult = mult }
	end

	-- Рог последнего рубежа: защитники у ворот каждой линии и сильные башни на несколько волн
	function Sim.horn(m, side)
		local H = Config.LaneDefense.horn
		-- счётчик уменьшается на выходе каждой новой волны: +1, чтобы обещанные волны были полными,
		-- а не «текущая недоигранная и ещё одна» (отчёт тестера 25)
		m.horn = m.horn or { 0, 0 }
		m.horn[side] = H.waves + 1
		for lane = 1, 3 do
			local gx = Map.GateX[lane]
			-- места, где ещё стоят защитники прошлого Рога, заняты: новые встают на свободные
			local taken = {}
			for _, u in ipairs(m.units) do
				if u.guard and u.side == side and u.lane == lane and u.hp > 0 then
					taken[u.guard.i] = true
				end
			end
			local left = H.guards
			for i = 1, H.guardsMax do
				if left == 0 then
					break
				elseif taken[i] then
					continue
				end
				left -= 1
				local x = baseX(side, gx - 6 - math.floor((i - 1) / 2) * 3)
				local z = Sim.laneZ(lane, x) + (((i - 1) % 2) - 0.5) * 4
				local u = spawnUnit(m, side, "Spear", H.guardRank, lane, x, z, false, nil, nil, H.guardLook)
				u.guard = { i = i, x = x, z = z, radius = H.guardRadius }
			end
		end
	end

	-- Действует ли сейчас Рог стороны side
	function Sim.hornOn(m, side)
		return m.horn ~= nil and m.horn[side] > 0
	end

	-- Открыт ли стороне Рог: внешние башни всех трёх линий пали. Башни не встают заново, так что это до конца матча.
	function Sim.hornOpen(m, side)
		for lane = 1, 3 do
			local list = m.towers[side][lane]
			if not list then
				return false
			end
			for _, t in ipairs(list) do
				if not t.isGateTower and t.hp > 0 then
					return false
				end
			end
		end
		return true
	end

	-- Почему герой на месте slot стороны side сейчас не может трубить (nil — можно).
	-- Перезарядка записана за местом, а не за игроком: вышел и вернулся (или бот встал на замену) — она та же.
	-- now — часы вызывающего (сервер даёт серверное время, тесты — время боя).
	function Sim.hornBlock(m, side, slot, now)
		if m.phase == "ended" or m.winner ~= nil then -- winner: Цитадель пала, идёт празднование
			return "только в матче"
		end
		if not Sim.hornOpen(m, side) then
			return "Рог откроется, когда падут внешние башни всех трёх линий"
		end
		if now < Sim.hornReadyAt(m, side, slot) then
			return "Рог перезаряжается"
		end
		return nil
	end

	function Sim.hornReadyAt(m, side, slot)
		return m.hornReady and m.hornReady[side][slot or 1] or 0
	end

	-- Герой на месте slot трубит: действие и перезарядка. Возвращает причину отказа или nil.
	function Sim.blowHorn(m, side, slot, now)
		local why = Sim.hornBlock(m, side, slot, now)
		if why then
			return why
		end
		m.hornReady = m.hornReady or { {}, {} }
		m.hornReady[side][slot or 1] = now + Config.LaneDefense.horn.cooldown
		Sim.horn(m, side)
		return nil
	end

	-- Новая волна: Рог действует ещё на одну волну меньше
	function Sim.hornWave(m, side)
		if Sim.hornOn(m, side) then
			m.horn[side] -= 1
		end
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

	-- Если Цитадели устояли до последнего хода (предел или страховка), побеждает тот, у кого осталось больше прочности построек.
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
