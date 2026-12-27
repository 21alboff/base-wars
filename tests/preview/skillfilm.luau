-- Съёмка показов способностей для окна прокачки: собирает skillfilm.py, печать кадра и эффекты — из attackfilm.luau.
-- Кто где стоит — Shared.SkillDemos, что вспыхивает и летит — настоящая постановка игры (SkillShow, StrikeFx).
-- Кроме строк attackfilm печатает: A волк, TONE вспышка, краска и видимость волка, S подпись.
local Beast, Creep = require("BeastPose"), require("CreepShow")
local Demos = require("SkillDemos").use(P)
local OUT = FILM_FPS -- кадров в секунду в готовом показе (12 у показов игры, skillfilm.py --fps для видео); считаем вдвое чаще
local SK, STAND = Beast.skeleton(false), 2.2
local UP3 = V3(0, 3, 0)

local function heroCf(h)
	return CFrame.new(h.x, 3 + (h.y or 0), h.z) * CFrame.Angles(0, h.yaw - math.pi / 2, 0)
end
local function foeCf(f)
	return CFrame.new(f.x, f.y, f.z) * CFrame.Angles(0, f.yaw + math.pi / 2, 0)
end

------------------------------------------------------------------
-- Что играет в каждом показе. c(t) — герой в эту секунду, foe(i) — где волк
------------------------------------------------------------------
local G = function(x, z)
	return V3(x, 0, z or 0)
end
local id, clock = nil, 0
local function sceneAt(t)
	return Demos.at(id, math.min(t, Demos.length(id) - 1e-3))
end
local function now()
	return sceneAt(clock)
end
local function hero()
	return heroCf(now().hero)
end
local function foe(i)
	local f = now().foes[i]
	return V3(f.x - 0.6, f.y + 2.1, f.z)
end
local LIVE = { follow = true, energy = true, alive = true } -- их эффект зовёт сам каждый кадр
local function cast(at, tag, more)
	return { at, function()
		local c = { cf = hero(), frame = hero, follow = function()
			return hero().Position
		end, dur = 1, r = 6 }
		for k, v in pairs(more or {}) do
			c[k] = type(v) == "function" and not LIVE[k] and v() or v
		end
		Show.play(tag, c)
	end }
end
local function blows(class, times, second, out)
	out = out or {}
	for i, at in ipairs(times) do
		local n = second and second[i] or i
		table.insert(out, { at + 0.09, function()
			local h = hero()
			Show.strike(class, n, h)
			if class == "mage" then
				Show.staffShot(h * V3(0, 1, -3.4), foe(1), n)
			end
		end })
		if class ~= "mage" then
			table.insert(out, { at + 0.12, function()
				Fx.sparks(foe(1), Show.PAL[class].accent, n == 3 and 16 or 9, 16)
			end })
		end
	end
	return out
end
local function join(...)
	local out = {}
	for _, list in ipairs({ ... }) do
		for _, q in ipairs(list) do
			table.insert(out, q)
		end
	end
	return out
end
local GOLD = Color3.fromRGB(255, 206, 80)
local function golden(at, r)
	return { at, function()
		local p = foe(1)
		Fx.ring({ center = G(p.X, p.Z), r = 0.6, r1 = r, width = 0.7, color = GOLD, life = 0.5 })
		Fx.fountain({ center = p, r = r * 0.8, count = 7, width = 0.5, colors = { GOLD, Color3.new(1, 1, 1) }, life = 0.55 })
		Fx.sparks(p, GOLD, 24, 20)
		Fx.light(p, GOLD, 18, 0.5)
	end }
end

local shots = { [3] = {}, [4] = {} }
for n, list in pairs(shots) do for i = 1, n do
	for shot = 0, 1 do
		table.insert(list, { 1.2 + shot * 1.35 + i * 0.2, function()
			local a = clock * 2.6 + i * 2.1
			Show.play("mage.W.C.shot", { from = hero().Position + V3(math.cos(a) * 4, 3.4, math.sin(a) * 4), to = foe(1) })
		end })
	end
end end
local CUES = {
	["mage.Q.A"] = { cast(0.6, "mage.Q.A", { from = V3(-8, 3, 0), center = G(3), r = 6 }) },
	["mage.Q.B"] = { cast(0.4, "mage.Q.B", { dur = 2.75 }) },
	["mage.W.A"] = { cast(0.5, "mage.W.A", { from = V3(-8, 3, 0), center = G(4.5), r = 6.5 }) },
	["mage.W.B"] = { cast(0.6, "mage.W.B", { from = V3(-9, 3, 0), to = V3(16, 3, 0) }) },
	["mage.W.C"] = join({ cast(0.3, "mage.W.C", { dur = 3.7, r = 12, orbs = 3 }) }, shots[3]),
	["mage.W.C.orb"] = join({ cast(0.3, "mage.W.C", { dur = 3.7, r = 12, orbs = 4 }) }, shots[4]),
	["mage.R.A"] = join({ cast(0.4, "mage.R.A", { places = { { 5, 1 }, { -5, 1 }, { -9.5, 3 } } }),
		cast(2.9, "mage.W.B", { from = V3(-7, 3, 0), to = V3(16, 3, 0) }) }, blows("mage", { 1.5, 2.1 })),
	["mage.E.A"] = { cast(0.5, "mage.W.B", { from = V3(-7, 3, 0), to = V3(7, 3, 0) }), { 0.95, function()
		for i = -1, 1 do
			Fx.ribbon({ p0 = foe(1), p1 = V3(2, 8 + i, 3 * i), p2 = V3(-5, 8 - i, 3 * i), p3 = hero().Position, width = 0.7, color = i == 0 and Show.PAL.mage.accent or Show.PAL.mage.edge, life = 0.9, draw = 0.7 })
		end
	end }, { 1.65, function()
		local h = hero().Position
		Fx.ring({ center = G(h.X), r = 4, r1 = 1.4, width = 0.7, color = Show.PAL.mage.accent, life = 0.6 })
		Fx.helix({ a = G(h.X), b = h + V3(0, 4, 0), r = 2.4, r1 = 0.8, turns = 1.5, phase = 0, width = 0.6, color = Show.PAL.mage.accent, life = 0.9, draw = 0.6 })
		Fx.sparks(h, Show.PAL.mage.edge, 20, 9)
	end } },
	["mage.E.B"] = { cast(0.4, "mage.W.B", { from = V3(-7, 3, 0), to = V3(7, 3, 0) }), cast(1.4, "mage.Q.B", { dur = 0.9 }),
		cast(2.4, "mage.W.B", { from = V3(-7, 3, 0), to = V3(7, 3, 0) }), golden(2.75, 6) },
	["mage.E.C"] = join(blows("mage", { 0.4, 1, 1.6 }), { { 1.92, function()
		Fx.dome({ center = G(4.8), r = 6, pal = Show.PAL.mage, life = 0.7 })
		Fx.ring({ center = G(4.8), r = 1, r1 = 7, width = 0.8, color = Show.PAL.mage.edge, life = 0.6 })
		for i = 2, 3 do
			Show.staffFork(foe(1), foe(1) + V3(1, 1, 0), foe(i))
		end
	end } }),
	["rogue.Q.A"] = { cast(0.5, "rogue.Q.A", { from = V3(-9, 3, 0), to = V3(1.5, 3, 0) }), cast(1.7, "rogue.Q.A", { from = V3(1.5, 3, 0), to = V3(10, 3, 0) }) },
	["rogue.Q.B"] = { cast(0.5, "rogue.Q.B", { center = G(-2), r = 6.5, dur = 3 }) },
	["rogue.W.A"] = join({ cast(0.2, "rogue.W.A") }, blows("rogue", { 1.05, 1.47, 1.89 }), { { 2.2, function()
		Fx.leaves({ center = foe(1), pal = Show.PAL.rogue, count = 10, spread = 1.4, speed = 3, rise = 4 })
	end }, { 2.8, function()
		Fx.leaves({ center = foe(1), pal = Show.PAL.rogue, count = 10, spread = 1.4, speed = 3, rise = 4 })
	end } }),
	["rogue.W.A.five"] = join({ cast(0.2, "rogue.W.A") }, blows("rogue", { 1.05, 1.47, 1.89, 2.31, 2.73 }, { 1, 2, 3, 1, 2 }), { { 3, function()
		Fx.leaves({ center = foe(1), pal = Show.PAL.rogue, count = 10, spread = 1.4, speed = 3, rise = 4 })
	end }, { 3.6, function()
		Fx.leaves({ center = foe(1), pal = Show.PAL.rogue, count = 10, spread = 1.4, speed = 3, rise = 4 })
	end } }),
	["rogue.W.B"] = { cast(0.6, "rogue.W.B", { r = 8 }) },
	["rogue.W.C"] = join({ cast(0.4, "rogue.W.C", { dur = 3.2, follow = function()
		return foe(1) + V3(0.6, 0.4, 0)
	end }) }, blows("rogue", { 1.7, 2.2, 2.7 })),
	["rogue.E.A"] = join(blows("rogue", { 1.5, 2.2 }, { 1, 3 }), { golden(1.62, 3.4), golden(2.32, 4.4) }),
	["rogue.E.B"] = join(blows("rogue", { 0.3, 0.8, 1.3, 2 }, { 1, 2, 1, 3 }), { golden(2.12, 5) }),
	["rogue.E.C"] = {},
	["necro.Q.A"] = { cast(0.5, "necro.Q.A", { from = G(0, -5.5), to = G(0, 5.5) }) },
	["necro.Q.B"] = { cast(0.5, "necro.Q.B", { center = G(-1), r = 7.5 }), { 1.5, function()
		Fx.swirl({ cf = Fx.plane(G(-1), 7), r = 7, color = Show.PAL.necro.edge, life = 1.4, speed = -120, alpha = 0.8 })
	end } },
	["necro.W.A"] = { cast(0.4, "necro.W.A.self"), cast(0.6, "necro.W.A", { center = G(-3.4, -2.4) }), cast(0.72, "necro.W.A", { center = G(-3.4, 2.4) }) },
	["necro.W.B"] = { cast(0.4, "necro.W.B.self") },
	["necro.W.C"] = { cast(1.1, "necro.W.C", { center = G(-5), r = 14, dur = 2.6 }), cast(1.65, "necro.W.A", { center = G(0.4, -2.6) }), cast(1.77, "necro.W.A", { center = G(1, 2.6) }) },
	["necro.E.A"] = join(blows("necro", { 0.6, 1.4, 2.2 }), { { 0, function()
		Fx.swirl({ cf = Fx.plane(G(-2.4), 7.5), r = 7.5, color = Show.PAL.necro.main, life = 3.5, speed = -90, alpha = 0.85 })
		Fx.ring({ center = G(-2.4), r = 7.5, r1 = 7.5, width = 0.6, color = Show.PAL.necro.edge, life = 3.5, hold = true, thin = true })
	end } }),
	["necro.E.B"] = { { 0.9, function()
		Fx.sparks(hero().Position, Color3.fromRGB(255, 90, 90), 16, 14)
	end }, { 1.5, function()
		local h = hero().Position
		Fx.dome({ center = G(h.X), r = 5, pal = Show.PAL.necro, life = 1 })
		Fx.blade({ a = G(h.X) - UP3, b = G(h.X) + V3(0, 12, 0), width = 2.4, color = Show.PAL.necro.edge, life = 0.9, draw = 0.25 })
		Fx.helix({ a = G(h.X), b = G(h.X) + V3(0, 8, 0), r = 2.8, r1 = 0.8, turns = 2, phase = 0, width = 0.7, color = Show.PAL.necro.edge, life = 1.2, draw = 0.6 })
		Fx.ring({ center = G(h.X), r = 1, r1 = 8, width = 0.9, color = Show.PAL.necro.edge, life = 0.7 })
		Fx.arc({ at = function()
			return CFrame.new(hero().Position)
		end, r = 3.4, from = 0, to = 300, tilt = 12, spin = 700, width = 0.5, color = Show.PAL.necro.edge, life = 2, hold = true })
	end } },
	["necro.E.C"] = {},
}
do -- Танец теней: тень летит от прошлого места к новому
	local D = Demos.DANCE
	local cues = { cast(D.go + 0.2, "rogue.R.A", { center = G(D.start), r = 7, dur = 1.2 }) }
	local last = V3(D.start, 3, 0)
	for i = 1, #D.order do
		local x, z, f = D.at(i)
		local from, to = last, V3(x, 3, z)
		last = to
		table.insert(cues, { D.time(i), function()
			Show.play("rogue.R.A.hit", { from = from, to = to, at = V3(f[1], 2.2, f[2]), n = i })
		end })
	end
	table.insert(cues, { D.time(#D.order) + D.beat, function()
		local points = {}
		for i, f in ipairs(D.foes) do
			points[i] = V3(f[1], 2.2, f[2])
		end
		Show.play("rogue.R.A.end", { center = G(9.6), points = points })
	end })
	CUES["rogue.R.A"] = cues
end
do -- Костяной исполин
	local D = Demos.GIANT
	local stand, z = D.stand, D.z
	local spot = G(D.x, z)
	local function crack(at, x, dz, r, n)
		return { at, function()
			Show.play("necro.R.A.crack", { center = G(x, dz), r = r, n = n })
		end }
	end
	local cues = { { 0.55, function()
		Show.play("necro.R.A", { center = spot, r = 7, dur = 2.6 })
	end }, crack(D.rise + 0.16, D.x + 1.5, z + 1.7, 1.8, 8), crack(D.rise + 0.34, D.x + 1.5, z - 1.7, 1.8, 8),
		crack(D.rise + 0.62, D.x + 2.6, z + 3.8, 2, 6), crack(D.rise + 0.78, D.x + 2.6, z - 3.8, 2, 6), crack(D.rise + 0.95, D.x, z, 4.2, 14), crack(D.rise + 1.3, D.x, z, 3.6, 8),
		{ D.rise + 2.02, function()
			Show.play("necro.R.A.roar", { at = V3(D.x + 0.6, 8.4, z) })
		end }, { D.slam + 0.88, function()
			Show.play("necro.R.A.slam", { center = G(stand + 5.6, z), r = 7 })
		end }, { D.sweep + 0.70, function()
			Show.play("necro.R.A.sweep", { cf = CFrame.lookAt(V3(stand, 4, z), V3(stand + 5, 4, z)), r = 8.4 })
		end }, { D.sink + 0.7, function()
			Show.play("necro.R.A.end", { center = G(stand, z), r = 6 })
		end }, crack(D.sink + 1.15, stand + 1.5, z, 4, 10), crack(D.sink + 1.6, stand, z, 3.4, 8) }
	for i = 0, 2 do
		local at = D.walk + 0.05 + i * 0.5
		table.insert(cues, crack(at, D.x + (at - D.walk) * D.speed + 2.2, z + (i % 2 == 0 and -2 or 2), 1.6, 3))
	end
	CUES["necro.R.A"] = cues
end
-- копии бьют и стреляют вслед за магом, каждая со своего места
local function cloneAt(i)
	local c = now().clones[i]
	return hero().Position + V3(c.x, 0, c.z)
end
for i = 1, 3 do
	for n, at in ipairs({ 1.5, 2.1 }) do
		table.insert(CUES["mage.R.A"], { at + 0.09 + 0.12 * i, function()
			Show.staffShot(cloneAt(i) + V3(1.5, 1.5, 0), foe(1), n)
		end })
	end
	table.insert(CUES["mage.R.A"], { 2.9 + 0.12 * i, function()
		local from, d = cloneAt(i), foe(1) - cloneAt(i)
		Show.play("mage.W.B.clone", { from = from, to = from + V3(d.X, 0, d.Z).Unit * 22 })
	end })
	table.insert(CUES["mage.R.A"], { 4.45, function()
		local at = cloneAt(i)
		Show.play("mage.R.A.end", { center = G(at.X, at.Z) })
	end })
end
do -- Арумагус
	local D = Demos.ARUMAGUS
	local x = D.stand
	local function body() -- середина груди исполина
		return V3(D.at(clock), 6.9, 0)
	end
	local function alive()
		return clock < D.blast
	end
	local cues = { { 0.3, function()
		Show.play("mage.R.B.gather", { center = G(D.x), at = V3(D.x, 5, 0), dur = 0.6 })
	end }, { D.form, function()
		Show.play("mage.R.B", { body = true, dur = D.blast - D.form, alive = alive, follow = function()
			return V3(D.at(clock), 3, 0)
		end, energy = function()
			return math.clamp((clock - D.beam) / 4, 0, 1)
		end })
	end }, { D.form + 0.36, function()
		Show.play("mage.R.B.grow", { at = V3(D.x, 7.4, 0) })
	end }, { D.form + 0.95, function()
		Show.play("mage.R.B.land", { center = G(D.x), r = 6 })
	end }, { D.beam + 0.2, function()
		Show.play("mage.R.B.beam", { dur = 1.4, size = 1.7, from = function()
			return body() + V3(1.1, -0.6, 0)
		end, to = function()
			return V3(15, 1.6, 0)
		end, alive = function()
			return clock < D.beam + 1.6
		end })
	end }, { D.nova + 0.4, function()
		Show.play("mage.R.B.land", { center = G(x + 3.6), r = 5 })
		Show.play("mage.R.B.nova", { center = G(x), r = 14 })
	end }, { D.drain + 0.1, function()
		Show.play("mage.R.B.field", { r = 13, dur = 1.7, follow = function()
			return V3(x, 3, 0)
		end, alive = function()
			return clock < D.boom
		end })
	end }, { D.boom, function()
		Show.play("mage.R.B.pull", { center = G(x), r = 14, dur = 0.45 })
	end }, { D.blast, function()
		Show.play("mage.R.B.boom", { center = G(x), r = 14, power = 1 })
	end } }
	for i = 0, 3 do
		table.insert(cues, { D.run + 0.06 + i * 0.34, function()
			Show.play("mage.R.B.step", { center = G(D.at(clock) + 1.4, i % 2 == 0 and 1.8 or -1.8) })
		end })
	end
	for n = 0, 3 do
		for i = 1, 5 do
			table.insert(cues, { D.drain + 0.25 + n * 0.35 + i * 0.02, function()
				Show.play("mage.R.B.drain", { from = foe(i), to = body() + V3(1.4, 0, 0) })
			end })
		end
	end
	CUES["mage.R.B"] = cues
end
for i = 0, 5 do
	table.insert(CUES["necro.W.B"], { 0.75 + i * 0.4, function()
		Show.play("necro.W.B", { from = hero().Position, to = foe(1) })
	end })
end
for i = 0, 8 do
	table.insert(CUES["rogue.E.C"], { i * 0.32, function()
		local h = hero().Position
		Fx.smoke(V3(h.X - 1.2, 0.5, 0), Color3.fromRGB(190, 180, 150), 2, 2.4, 3)
		Fx.blade({ a = h + V3(1, (i % 3 - 1) * 1.4, (i % 2) * 2 - 1), b = h + V3(-9, (i % 3 - 1) * 1.4, (i % 2) * 2 - 1), width = 0.45, color = i % 2 == 0 and Show.PAL.rogue.edge or Show.PAL.rogue.core, life = 0.45, thin = true })
		if i % 2 == 0 then
			Fx.leaves({ center = h - V3(1, 2, 0), pal = Show.PAL.rogue, count = 5, spread = 1.4, speed = 6, rise = 2 })
		end
	end })
end
for i, at in ipairs({ 1, 2.3 }) do
	CUES["necro.E.C"][i] = { at, function()
		local h = hero().Position
		Fx.ring({ center = G(h.X), r = 1, r1 = 5, width = 0.8, color = Color3.fromRGB(190, 176, 150), life = 0.55 })
		Fx.debris({ center = G(h.X), r = 3, count = 8, color = Color3.fromRGB(104, 98, 104) })
		Fx.sparks(h + V3(1.6, 0.4, 0), Color3.fromRGB(255, 225, 150), 16, 16)
		Fx.smoke(G(h.X), Color3.fromRGB(168, 152, 124), 4, 4, 7)
	end }
end
for _, class in ipairs({ "mage", "rogue", "necro" }) do
	CUES["strike." .. class] = blows(class, { 0.4, 1.02, 1.64 })
end

------------------------------------------------------------------
-- Кадры
------------------------------------------------------------------
local function wolf(n, m, f, dt)
	local place = foeCf(f) * CFrame.new(0, STAND, 0) * CFrame.Angles(f.tilt, 0, 0) * CFrame.Angles(0, 0, f.roll)
	local jump = math.clamp(f.y / 1.2, 0, 1)
	local body = Beast.act(m.st, foeCf(f) * CFrame.new(0, STAND, 0), __NOW, dt, nil, function(want)
		want("Jaw")[4] -= 0.65 * jump + 0.5 * f.hit
		want("Head")[4] += 0.25 * jump + 0.35 * f.hit
		want("Chest")[4] += 0.2 * f.hit
	end)
	local moves = { Body = CFrame.new(0, STAND, 0) * body }
	for name, b in pairs(m.bones) do
		moves[name] = b[1].Transform
	end
	local out = {}
	local function moved(name)
		if name == "Body" then
			return CFrame.new(0, -STAND, 0) * moves.Body
		end
		local at = CFrame.new(SK.at[name])
		return moved(SK.up[name]) * at * (moves[name] or CFrame.identity) * at:Inverse()
	end
	table.insert(out, "Body," .. vec(moved("Body").Position) .. "," .. vec(moved("Body").RightVector) .. "," .. vec(moved("Body").UpVector))
	for name in pairs(SK.at) do
		local cf = moved(name)
		table.insert(out, name .. "," .. vec(cf.Position) .. "," .. vec(cf.RightVector) .. "," .. vec(cf.UpVector))
	end
	print("A " .. n .. " Creep_Wolf 1 " .. frameOf(place) .. " " .. table.concat(out, ";"))
	print("TONE " .. n .. " " .. n3(f.hit) .. " " .. (f.tint and table.concat(f.tint, ",") or "-") .. " " .. n3(1 - f.fade))
end

-- Боевая стойка между способностями: колени согнуты, оружие наготове, герой дышит
local STANCE = {
	mage = { root = { 0, -14, 0, 0, -0.12, 0 }, waist = { -6, 8, 0 }, neck = { 4, 8, 0 }, rs = { 32, 12, 8 }, re = { 58, 0, 0 }, ls = { 22, -10, -14 }, le = { 62, 0, 0 }, rh = { -14, 0, 7 }, rk = { -16, 0, 0 }, lh = { 20, 0, -8 }, lk = { -24, 0, 0 }, ra = { 10, 0, 0 }, blade = -6 },
	rogue = { root = { 0, 26, 0, 0, -0.32, 0 }, waist = { -14, -10, 0 }, neck = { 8, -12, 0 }, rs = { 30, 16, 14 }, re = { 72, 0, 0 }, ls = { 48, -16, -10 }, le = { 78, 0, 0 }, rh = { -20, 0, 12 }, rk = { -34, 0, 0 }, lh = { 38, 0, -12 }, lk = { -46, 0, 0 }, ra = { 18, 0, 0 }, blade = 62 },
	necro = { root = { 0, -18, 0, 0, -0.2, 0 }, waist = { -8, 8, 0 }, neck = { 5, 8, 0 }, rs = { 40, 8, 10 }, re = { 56, 0, 0 }, ls = { 24, -12, -20 }, le = { 48, 0, 0 }, rh = { -16, 0, 10 }, rk = { -22, 0, 0 }, lh = { 28, 0, -12 }, lk = { -36, 0, 0 }, ra = { 14, 0, 0 }, blade = 48 },
}
local live = nil -- { была ли способность, когда сменилось, поза в тот миг, последняя поза }
local function posed(class, h, t)
	local acting = next(h.pose) ~= nil
	local goal
	if acting then
		goal = table.clone(h.pose)
		goal.blade = h.blade or (class == "mage" and 0 or 90)
	else
		goal = table.clone(STANCE[class])
		local breath = math.sin(t / Demos.length(id) * math.pi * 4)
		goal.waist = { goal.waist[1] + 2.2 * breath, goal.waist[2], 0 }
		goal.rs = { goal.rs[1] + 3 * breath, goal.rs[2], goal.rs[3] }
		goal.ls = { goal.ls[1] - 3 * breath, goal.ls[2], goal.ls[3] }
	end
	if not live then
		live = { acting, -9, goal, goal }
	elseif live[1] ~= acting then
		live = { acting, t, live[4], goal }
	end
	local k = math.clamp((t - live[2]) / (acting and 0.07 or 0.2), 0, 1)
	live[4] = k < 1 and P.mix(live[3], goal, k * k * (3 - 2 * k)) or goal
	return live[4], live[4].blade
end

local all = {}
for name in pairs(Demos.scenes) do
	table.insert(all, name)
end
table.sort(all)
for _, name in ipairs(all) do
	if ONLY ~= "all" and not string.find("," .. ONLY .. ",", "," .. name .. ",", 1, true) then
		continue
	end
	id, clock, live = name, 0, nil
	local class = string.match(name, "^strike%.(%a+)") or string.match(name, "^%a+")
	local pack = {}
	for i = 1, #sceneAt(0).foes do
		local bones = {}
		for b in pairs(SK.at) do
			bones[b] = { {}, CFrame.identity, CFrame.identity }
		end
		pack[i] = { bones = bones, st = Beast.actor(Instance.new("Model"), false, 1, bones) }
		pack[i].st.seed = i * 1.7
	end
	local eye, look, fov = Demos.camera(name, ASPECT)
	print("CLIP " .. name .. "|" .. name)
	print("VIEW " .. table.concat(eye, ",") .. " " .. table.concat(look, ","))
	camera(V3(eye[1], eye[2], eye[3]), V3(look[1], look[2], look[3]))
	local base, done = __NOW + 5, {}
	local real = print
	for f = -20, math.floor(Demos.length(name) * OUT + 0.5) * 2 - 1 do -- первые кадры — разгон позы волков
		clock = math.max(0, f / OUT / 2)
		__NOW = base + f / OUT / 2
		local keep = f >= 0 and f % 2 == 0
		print = keep and real or function() end
		for i, q in ipairs(CUES[name] or {}) do
			if f >= 0 and not done[i] and clock >= q[1] then
				done[i] = true
				q[2]()
			end
		end
		Fx.step(__NOW)
		local s = now()
		HERO_AT = heroCf(s.hero) * CFrame.new(0, 0.05, 0)
		local pose, blade = posed(class, s.hero, clock)
		bodyFrame("x", pose, blade, class) -- печатает и начало кадра
		if s.hero.alpha < 0.5 then
			print("HIDE 1") -- героя не видно: он сгусток энергии
		end
		for _, c in ipairs(s.clones or {}) do
			print("CL " .. n3(c.x) .. " " .. n3(c.z) .. " " .. n3(c.a) .. (c.ago and " " .. math.floor(c.ago * OUT + 0.5) or ""))
		end
		for _, q in ipairs(s.giant or {}) do
			print("GIANT " .. q[1] .. " " .. n3(q[2]) .. " " .. n3(q[3]) .. " " .. n3(q[4]) .. " " .. n3(q[5]))
		end
		for i, w in ipairs(s.foes) do
			wolf(i, pack[i], w, 1 / OUT / 2)
		end
		for _, e in ipairs(s.fx) do -- подписи; простое «урон» и «удар» видно и так
			if e.kind == "text" and e.text ~= "урон" and e.text ~= "удар" then
				print("S " .. table.concat({ e.x .. "," .. e.y .. "," .. e.z, n3(e.size), table.concat(e.c, ","), n3(e.a), e.text }, " "))
			end
		end
		dump()
	end
	print = real
	table.clear(bits)
	__NOW += 60
	Fx.step(__NOW)
end
