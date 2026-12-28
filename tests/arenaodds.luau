-- Пробные бои Арены: сколько раз из ста побеждает игрок разного умения с оружием своего уровня, на один и на два ниже.
-- Боссы настоящие (Server.Trials.Monsters и их бои), герой — кукла: видит опасное место, через время реакции уходит кратчайшим
-- путём, часть ударов просыпает. Сеть настоящая: вспышку он видит на VIEW секунд позже, а сервер видит его на LATE позади. Собирает и запускает tests/arenaodds.py. HALL, FIGHTS, MIGHTS, WORKS задаёт он.
--
-- Цель (решение ilias 27.12.2026): опытный со своим боссом почти всегда, средний примерно в двух боях из трёх; на два уровня
-- выше опытный примерно в 3 из 10. Новому боссу нужна своя ветка в hazards: где сейчас опасно и с какого мига это видно.
local TR, AR, Monsters = require("TrialRules"), require("ArenaRules"), require("Monsters")
local GR, RR, MR, CR, PR = require("GravediggerRules"), require("RobotRules"), require("MinotaurRules"), require("CityRules"), require("PaladinRules")
local KR = require("CircusRules")
local YR = require("YetiRules")
local SHARP = require("OgreRules").Sharp

local SKILLS = { -- react — реакция, miss — доля проспанных замахов, aim — доля попаданий, tap — как часто жмёт в захвате
	{ "опытный", react = 0.3, miss = 0.1, aim = 0.92, tap = 0.15 },
	{ "средний", react = 0.38, miss = 0.22, aim = 0.82, tap = 0.2 },
	{ "новичок", react = 0.45, miss = 0.4, aim = 0.7, tap = 0.25 },
}
local HEALTH, SPEED, SWING, EDGE = 120, 16, 0.45, 46
local MULT = { 1, 1, 1.5 } -- серия ударов
local VIEW, LATE = 0.1, 0.2
local PUSH = { weak = 1.8, medium = 3.2, strong = 5.8, none = 0 } -- на сколько стадов относит удар
local rnd = Random.new(7)
local jobs = {}
task.delay = function(t, f, ...)
	local args = { ... }
	table.insert(jobs, { __NOW + t, function()
		f(table.unpack(args))
	end })
end
hum.Health = 1e9
hero.GetNetworkPing = function()
	return 0.05
end

local function ring(at, r)
	return function(p)
		return flat(p - at).Magnitude <= r
	end
end
local function rings(list, r)
	return function(p)
		for _, at in ipairs(list) do
			if flat(p - at).Magnitude <= r then
				return true
			end
		end
		return false
	end
end
local function lane(from, dir, half, long)
	return function(p)
		local d = flat(p - from)
		local along = d:Dot(dir)
		return along > -1 and along < long and math.abs(d.X * dir.Z - d.Z * dir.X) <= half
	end
end
-- зона в осях босса; k чуть меньше 1 — запас в полшага
local function zone(at, inside, k)
	return function(p)
		local q = at:PointToObjectSpace(p)
		return inside(q.X * k, q.Z * k)
	end
end

-- add(имя, где опасно, видно ли уже). Видно = "seen": лежит на полу, реакция не нужна
local hazards = {}
function hazards.ogre(m, _, add)
	local a, cane = m.ogre.act, m.ogre.cane
	if a then
		local mv = SHARP[a.move]
		if a.move == "smash" or a.move == "throw" then
			add(a.move .. a.at, function(p)
				return flat(p - a.to).Magnitude <= mv.radius + 0.6
			end, a.locked)
		elseif a.move ~= "spin" then
			add(a.move .. a.at, function(p)
				local d = flat(p - m.root.Position)
				return d.Magnitude <= mv.reach + 1.3 and (d.Magnitude < 1 or d.Unit:Dot(a.look) >= mv.cos - 0.05)
			end, a.locked)
		end
	end
	if cane and __NOW < cane.landAt then
		add("cane" .. cane.landAt, ring(cane.to, SHARP.throw.radius + 0.6), true)
	end
end
function hazards.gravedigger(m, _, add)
	if m.windupUntil then
		local f = m.move == "pit" and ring(m.pitAt, GR.PIT_R + 0.5) or zone(m.strikeAt, m.move == "slap" and GR.inSlap or GR.inThrow, 0.95)
		add(m.move .. m.attacks, f, m.locked)
	end
	for _, pit in ipairs(m.pits or {}) do
		if not pit.hit[hero] then
			add(tostring(pit), ring(pit.at, GR.PIT_R + 0.5), "seen")
		end
	end
end
function hazards.bones(m, _, add)
	if m.windupUntil then
		add("bite" .. m.windupUntil, ring(m.biteAt, GR.BITE_R + GR.TOUCH + 0.3), true)
	end
end
function hazards.robot(m, now, add)
	local function jet(from)
		return zone(m.strikeAt, function(x, z)
			return RR.inJet(x, z, from, RR.JET_TIME)
		end, 0.97)
	end
	local pools = RR.POOL_R + 0.8
	if m.windupUntil then
		add(m.move .. m.attacks, m.move == "saw" and zone(m.strikeAt, RR.inSaw, 0.96) or m.move == "steam" and jet(0)
			or m.move == "hammer" and ring(m.slamAt, RR.HIT_R + RR.TOUCH + 0.4) or rings(m.spots, pools), true)
	end
	if m.jet then
		add("steam" .. m.attacks, jet(now - m.jet.from), true)
	end
	if m.splash then
		add("ladle" .. m.attacks, rings(m.splash.spots, pools), true)
	end
	for _, l in ipairs(m.lava or {}) do
		add(tostring(l), rings(l.spots, pools), "seen")
	end
end
function hazards.minotaur(m, _, add)
	local half = MR.LANE / 2 + 0.8
	if m.windupUntil then
		add(m.move .. m.attacks, m.move == "sweep" and zone(m.strikeAt, MR.inSweep, 0.95) or m.move == "slam" and zone(m.slamAt, function(x, z)
			return MR.onCrack(m.cracks, x, z, 0)
		end, 1) or lane(m.dashFrom, m.dashDir, half, math.huge), true)
	elseif m.dashUntil then
		add("charge" .. m.attacks, lane(m.dashFrom + m.dashDir * (m.dashNow or 0), m.dashDir, half, math.huge), true)
	end
end
function hazards.city(m, now, add)
	local function beam(from)
		return zone(m.strikeAt, function(x, z)
			return CR.inBeam(x, z, from, CR.BEAM_TIME)
		end, 0.99)
	end
	if m.windupUntil then
		add(m.move .. m.attacks, m.move == "beam" and beam(0) or ring(m.slamAt, (m.move == "punch" and CR.FIST_R or CR.FOOT_R) + 0.8), true)
	end
	if m.beam then
		add("beam" .. m.attacks, beam(now - m.beam.from), true)
	end
	if m.volley then
		add("volley" .. m.volley.hitAt, rings(m.volley.spots, CR.ROCKET_R + 0.8), true)
	end
	if m.fly and m.telegraph then
		add("land" .. m.fly.at, ring(m.fly.home, CR.LAND_R + 0.8), true)
	end
end
function hazards.fakir(m, _, add)
	local b = m.burning
	if m.windupUntil or b then
		local move = b and b.move or m.move
		add(move .. m.attacks, move == "stream" and zone(m.strikeAt, KR.inStream, 0.95) or ring(m.spot, KR.RING_R + 0.5), b and "seen" or m.locked)
	end
end
function hazards.juggler(m, _, add)
	if m.windupUntil then
		add("bomb" .. m.attacks, ring(m.spot, KR.BOMB_R + 0.5), m.locked)
	end
	for _, b in ipairs(m.bombs or {}) do
		if not b.back then
			add("bomb" .. m.attacks, ring(b.to, KR.BOMB_R + 0.5), true)
		end
	end
end
function hazards.drummer() end -- обруч перепрыгивает, см. ниже
function hazards.paladin(m, now, add)
	local a = m.act
	if not a then
		return
	end
	local t = (now - a.at) * a.rate
	if a.move == "combo" then
		if t < PR.SWINGS[2] then
			add("swing" .. m.attacks, zone(m.strikeAt, PR.inSwing, 0.96), true)
		elseif t < PR.SLAM then
			add("slam" .. m.attacks, zone(m.strikeAt, PR.inSlam, 0.96), t >= PR.SLAM_LOCK)
		end
	elseif a.move == "throw" and t < PR.CATCH then
		add("throw" .. m.attacks, zone(m.strikeAt, function(x, z)
			return math.abs(x) <= PR.THROW_HALF + PR.TOUCH + 0.3 and z < 2
		end, 1), t >= PR.THROW_LOCK)
	elseif a.move == "eclipse" and t < PR.ECLIPSE then
		local lit = rings(m.holy, PR.HOLY_R - 1)
		add("eclipse" .. m.attacks, function(p)
			return not lit(p)
		end, true)
	elseif a.move == "rays" and t < PR.RAYS_TO then
		local t1 = math.max(t, PR.RAYS_FROM)
		for i = 0, 3 do -- лучи видно всё время: держится от них подальше
			add("rays" .. m.attacks, zone(m.strikeAt, function(x, z)
				return PR.inRays(x, z, t1 + i * 0.25, m.way, PR.BEAM_HALF + 0.6)
			end, 1), true)
		end
	elseif a.move == "burst" and t < PR.BURST then
		add("burst", ring(m.root.Position, PR.BURST_R + 0.5), true)
	elseif a.move == "pray" and a.len - t < 0.5 and m.prayFrom - m.hum.Health < m.hum.MaxHealth * PR.PRAY_BREAK * 0.8 then
		add("burst", ring(m.root.Position, PR.BURST_R + 0.5), true)
	end
end
function hazards.yeti(m, _, add)
	if m.windupUntil then
		local f = m.move == "bite" and ring(m.biteAt, YR.BITE_R + 0.5) or m.move == "break" and function(p)
			return YR.onCrack(m.cracks, p.X - m.drillAt.X, p.Z - m.drillAt.Z, 0)
		end or zone(m.strikeAt, m.move == "hook" and YR.inHook or YR.inSlap, 0.95)
		add(m.move .. m.attacks, f, m.move == "break" or m.locked)
	end
	if m.againAt then
		add("again" .. m.attacks, zone(m.strikeAt, YR.inSlap, 0.95), true)
	end
	if m.water then
		add(tostring(m.water), function(p)
			return YR.onCrack(m.water.list, p.X - m.water.at.X, p.Z - m.water.at.Z, 0)
		end, "seen")
	end
end
function hazards.charge(m, _, add)
	if m.windupUntil or m.dashUntil then
		add("charge" .. m.attacks, lane(m.dashFrom, m.dashDir, 3.5, m.dashLen + 1), true)
	end
end
function hazards.slam(m, _, add)
	if m.windupUntil then
		add("slam" .. m.attacks, ring(m.strikePos, m.spec.radius + 0.4), true)
	end
end
function hazards.melee(m, _, add)
	if not m.windupUntil then
		return
	end
	local r = m.spec.sweepRadius and m.spec.sweepRadius + 0.4
	add("hit" .. m.attacks, m.sweep and function(p)
		local d = flat(p - m.strikePos)
		local along = d:Dot(m.sweepLook)
		return along >= -1.3 and along <= r and (d - m.sweepLook * along).Magnitude <= r
	end or function(p)
		return flat(p - m.root.Position).Magnitude <= m.spec.range + 1.8
	end, true)
end

local DIRS = {}
for i = 0, 23 do
	DIRS[i + 1] = Vector3.new(math.cos(i * math.pi / 12), 0, math.sin(i * math.pi / 12))
end
local function reach(m) -- до большого босса меч достаёт раньше, чем до его середины
	return m and m.spec.weight < 0.6 and 7.5 or 9
end

-- Один бой. Возвращает: победа, герой пал
local function fight(weapon, skill)
	local def = TR.Levels[HALL]
	local power = TR.weaponDamage(weapon) * TR.levelShare(weapon, HALL)
	local folder = Instance.new("Folder")
	folder.Parent = workspace
	for _, k in ipairs({ "Held", "PitUntil", "SlowUntil", "SlowMult" }) do
		hero:SetAttribute(k, nil)
	end
	local mons, pack, goals, decoys = {}, {}, {}, {}
	local hp, t, stunned, lastHit = HEALTH, 0, 0, {}
	local pos, shove = Vector3.new(0, 3, -14), Vector3.zero
	local path = {} -- где герой был: сервер получает его место с опозданием
	local api = { broadcast = function() end }
	function api.damageHero(_, amount, model, from, opts)
		if (lastHit[model] or 0) + 0.3 > __NOW then
			return "immune"
		end
		lastHit[model] = __NOW
		hp -= math.floor(AR.blow(amount, weapon, HALL, HEALTH) + 0.5)
		if opts.drag then -- крюк тащит
			shove, stunned = flat(opts.drag.velocity) * opts.drag.time, __NOW + opts.drag.time
			return "hit"
		end
		local far, d = PUSH[opts.knock or "weak"] or PUSH.weak, flat(pos - from)
		if far > 0 then
			shove, stunned = (d.Magnitude > 0.1 and d.Unit or Vector3.xAxis) * far, __NOW + 0.25
		end
		return "hit"
	end
	local function add(m)
		m.center, m.leash = Vector3.zero, 45
		m.hum.MoveTo = function(_, p)
			goals[m] = p
		end
		table.insert(mons, m)
		return m
	end
	function api.summon(boss, kind, at, health)
		return add(Monsters.spawn(kind, at, 0, folder, boss.pack, 0, health))
	end
	function api.own(model, _, hit)
		table.insert(decoys, { model = model, hit = hit })
	end
	local health = TR.packHp(HALL)
	for i, e in ipairs(def.pack) do
		pack[i] = add(Monsters.spawn(e[1], Vector3.new(e[2], 0, e[3]), 0, folder, pack, #def.pack > 1 and (i - (#def.pack + 1) / 2) * 0.9 or 0, health[i]))
		pack[i].spread = def.spread
	end

	local awake, noticed, jumps = {}, {}, {}
	local combo, swingAt, tapped, jumpUntil, win = 0, 0, 0, 0, false
	while t < def.time + TR.ENRAGE_DELAY and hp > 0 do
		local dt = 0.1 + rnd:NextNumber() * 0.017 -- сервер думает по Heartbeat: шаг чуть больше 0,1
		t += dt
		__NOW += dt
		for i = #jobs, 1, -1 do
			if __NOW >= jobs[i][1] then
				table.remove(jobs, i)[2]()
			end
		end
		-- кого бить: ближнего, вожака раньше волков; пока босс в воздухе — наводчиков
		local target, best, left = nil, math.huge, false
		for _, m in ipairs(mons) do
			if Monsters.alive(m) then
				left = left or m.kind ~= "Bones"
				local d = flat(m.root.Position - pos).Magnitude - (m.spec.leader and 6 or 0)
				if not m.immune and d < best then
					target, best = m, d
				end
			end
		end
		if not left then
			win = true
			break
		end
		local decoy
		for _, d in ipairs(target and {} or decoys) do
			local far = d.model.Parent and flat(d.model.PrimaryPart.Position - pos).Magnitude
			if far and far < best then
				decoy, best = d, far
			end
		end
		local at = target and target.root.Position or decoy and decoy.model.PrimaryPart.Position
		local to = at and flat(at - pos) or Vector3.zero
		-- что герой уже заметил
		local seen = {}
		for _, m in ipairs(mons) do
			if Monsters.alive(m) then
				local see = assert(hazards[m.ogre and "ogre" or m.spec.behavior], "нет опасных мест для " .. m.spec.behavior)
				see(m, __NOW, function(name, inside, visible)
					local id = tostring(m) .. name
					if awake[id] == nil then
						awake[id] = rnd:NextNumber() >= skill.miss
					end
					if visible and not noticed[id] then
						noticed[id] = __NOW + VIEW + (rnd:NextNumber() - 0.5) * 0.2
					end
					if visible == "seen" or awake[id] and noticed[id] and __NOW - noticed[id] >= skill.react then
						table.insert(seen, inside)
					end
				end)
			end
		end
		local function bad(p)
			for _, inside in ipairs(seen) do
				if inside(p) then
					return true
				end
			end
			return false
		end
		-- куда идти
		local go, flee = Vector3.zero, bad(pos)
		if flee then
			local least = math.huge
			for _, d in ipairs(DIRS) do
				for s = 1, 22 do
					if s >= least then
						break
					end
					local p = pos + d * s
					if flat(p).Magnitude < EDGE - 2 and not bad(p) then
						least, go = s + (d:Dot(to) < 0 and 0.2 or 0), d -- при равном пути остаётся ближе к боссу
						break
					end
				end
			end
		elseif at and to.Magnitude > reach(target) - 2.5 and not bad(pos + to.Unit * 1.7) then
			go = to.Unit
		end
		for _, m in ipairs(mons) do -- волны перепрыгивает
			for _, w in ipairs(m.waves or m.ring and { m.ring } or {}) do
				if jumps[w] == nil then
					jumps[w] = rnd:NextNumber() >= skill.miss
				end
				local since, d, wave = __NOW - w.from, flat(pos - w.at).Magnitude, (m.ring and CR or RR).wave
				if jumps[w] and since >= 0 and wave(since + 0.15) >= d and wave(since) < d + 1 then
					jumps[w], jumpUntil = false, __NOW + 0.55
				end
			end
		end
		for _, m in ipairs(mons) do -- и обручи
			for _, w in ipairs(m.hoops or {}) do
				if jumps[w] == nil then
					jumps[w] = rnd:NextNumber() >= skill.miss
				end
				if jumps[w] and flat(Vector3.new(w.x, 0, w.z) - pos).Magnitude < KR.HOOP_SPEED * 0.3 then
					jumps[w], jumpUntil = false, __NOW + 0.55
				end
			end
		end
		local held = hero:GetAttribute("Held") ~= nil
		if held then
			tapped += dt
			if tapped >= skill.tap then
				tapped = 0
				Fight.tap(hero)
			end
		end
		local stuck = held or (hero:GetAttribute("PitUntil") or 0) > __NOW or __NOW < stunned
		local slow = (hero:GetAttribute("SlowUntil") or 0) > __NOW and hero:GetAttribute("SlowMult") or 1
		local v = stuck and Vector3.zero or go * SPEED * slow
		pos += v * dt + shove
		shove = Vector3.zero
		if flat(pos).Magnitude > EDGE then
			pos = flat(pos).Unit * EDGE + Vector3.new(0, 3, 0)
		end
		if root.Anchored then -- в лапах у Стива
			pos = Vector3.new(root.Position.X, 3, root.Position.Z)
		else
			table.insert(path, { t = __NOW, at = CFrame.new(pos.X, __NOW < jumpUntil and 7 or 3, pos.Z), v = v })
			while path[2] and path[2].t <= __NOW - LATE do
				table.remove(path, 1)
			end
			root.CFrame, root.AssemblyLinearVelocity = path[1].at, path[1].v
		end
		-- удары героя
		if __NOW >= swingAt and not flee and not stuck and at and flat(at - pos).Magnitude <= reach(target) then
			combo = combo % 3 + 1
			swingAt = math.max(swingAt, __NOW - 0.11) + SWING
			if rnd:NextNumber() < skill.aim then
				if decoy then
					decoy.hit()
				end
				for _, m in ipairs(target and mons or {}) do
					local d = flat(m.root.Position - pos)
					if Monsters.alive(m) and d.Magnitude <= reach(m) and (m == target or d.Magnitude < 2 or d.Unit:Dot(to.Unit) > -0.2) then
						Monsters.damage(m, power * MULT[combo] * (m == target and 1 or TR.SIDE_SHARE), d.Magnitude > 0.1 and d.Unit or Vector3.xAxis,
							combo == 3 and "medium" or "weak", false, hero)
					end
				end
			end
		end
		-- босс идёт и думает
		for _, m in ipairs(mons) do
			if Monsters.alive(m) then
				local goal = goals[m]
				local free = not m.windupUntil and __NOW >= m.stunUntil and not (m.ogre and m.ogre.act)
				if m.dashUntil and __NOW <= m.dashUntil then
					m.root.CFrame += m.dashDir * (m.spec.dashSpeed * dt)
				elseif goal and (free or m.chasing) then
					local d = flat(goal - m.root.Position)
					if d.Magnitude > 0.2 then
						local p = m.root.Position + d.Unit * math.min(d.Magnitude, m.hum.WalkSpeed * dt)
						m.root.CFrame = CFrame.lookAt(p, p + d)
					end
				end
				Monsters.think(m, __NOW, { { player = hero, root = root } }, api)
			end
		end
	end
	for _, m in ipairs(mons) do
		if m.ogre then
			m.ogre:stop()
		end
		Monsters.destroy(m)
	end
	folder:Destroy()
	table.clear(jobs)
	table.clear(__ALL) -- заглушка помнит все детали: без этого память кончается
	return win and hp > 0, hp <= 0
end

local def = TR.Levels[HALL]
local might, work = def.might or 1, def.work
for _, w in ipairs(WORKS or { work }) do
	for _, k in ipairs(MIGHTS or { might }) do
		def.might, def.work = k, w
		local line = string.format("%2d %s, might %.2f, work %.2f:", HALL, def.name, k, w)
		for _, skill in ipairs(SKILLS) do
			line ..= " | " .. skill[1]
			for under = 0, math.min(2, def.weapon - 1) do
				local wins, dead = 0, 0
				for _ = 1, FIGHTS do
					local won, fell = fight(def.weapon - under, skill)
					wins += won and 1 or 0
					dead += fell and 1 or 0
				end
				line ..= string.format(" %s%d%% (пал %d%%)", under == 0 and "свой " or "−" .. under .. " ", math.round(wins / FIGHTS * 100), math.round(dead / FIGHTS * 100))
			end
		end
		print(line)
	end
end
