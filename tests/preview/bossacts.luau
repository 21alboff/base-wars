-- Сценки боссов перед боем (BossActs) на заглушке: собирает bossacts.py, печать кадра и эффекты — из attackfilm.luau
local Acts, Bosses, Rules = require("BossActs"), require("TrialBosses"), require("TrialRules")
local Beast, Giant, Creep = require("BeastPose"), require("GiantPose"), require("CreepShow")
local NAMES = { "Серый волк", "Могильщик", "Пара волков", "Вожак и стая", "Каменный голем", "Стив", "Два секача", "Совет вожаков", "Голем и его стая", "Король троллей" }
local MOUTH = { wolf = { 0.55, -2.9, 14 }, boar = { 0.2, -2.6, 8 }, golem = { 3, -1.6, 0 }, troll = { 2.7, -1.8, 0 }, ogre = { 2, -2.9, 0 } }
local STAND = { wolf = 2.2, boar = 2.05, golem = 5.4, troll = 5, ogre = 5 } -- центр тела над подошвой при scale 1
local Sign, Signs = require("BossSign"), require("BossSigns")
local Throne, Ogre = require("ThroneShow"), require("OgrePose")
-- в игре кости сидящего висят в самой модели; здесь места всех костей нужны числами (ogre_rig.py, Seated)
for name, p in pairs({
	Belly = { 0, 1.686, -2.465 }, Head = { 0, 4.93, -0.98 }, Jaw = { 0, 4.99, -2.1 }, Chin = { 0, 4.09, -3 },
	Arm = { 2.26, 3.72, -0.431 }, Fore = { 4.181, 2.477, -0.544 }, Hand = { 4.802, 3.946, -1.109 }, Fing = { 4.746, 4.85, -1.674 },
	Thumb = { 4.407, 4.737, -1.448 }, Leg = { 1.921, 0.104, -0.77 }, Shin = { 3.164, 0.556, -4.16 }, Foot = { 3.277, -2.156, -4.16 },
}) do
	if Ogre.AT[name] then
		Ogre.SEAT[name] = Vector3.new(p[1], p[2], p[3])
	else
		Ogre.SEAT[name .. "R"], Ogre.SEAT[name .. "L"] = Vector3.new(p[1], p[2], p[3]), Vector3.new(-p[1], p[2], p[3])
	end
end
local T = Bosses.Full

-- Скелет крысолюда: места костей при росте 1 и старшие, пишет bossacts.py из tools/hdcloud/porter_rig.py
local PORTER = { HEIGHT = require("PorterClips").HEIGHT, sk = __PORTER__ }
function PORTER.bones(moves)
	local done, out = {}, {}
	local function moved(name)
		if not done[name] then
			local b = PORTER.sk[name]
			local move = moves[name] or CFrame.identity
			if name == "Hips" then
				move = CFrame.new(move.Position / PORTER.HEIGHT) * move.Rotation
			end
			local at = CFrame.new(b[1], b[2], b[3])
			done[name] = (b[4] and moved(b[4]) or CFrame.identity) * at * move * at:Inverse()
		end
		return done[name]
	end
	for name in pairs(PORTER.sk) do
		local m = moved(name)
		table.insert(out, name .. "," .. vec(m.Position) .. "," .. vec(m.RightVector) .. "," .. vec(m.UpVector))
	end
	return table.concat(out, ";")
end

local function herdOf(level)
	local pack, list, xs = Rules.Levels[level].pack, {}, {}
	for order, entry in ipairs(pack) do
		local spec = Rules.Monsters[entry[1]]
		local look = spec.look
		local up = look == "ogre" and { at = {}, up = {} } or Giant.skeleton(look) or Beast.skeleton(look == "boar")
		local bones = {}
		for name in pairs(up.at) do
			bones[name] = { {}, CFrame.identity, CFrame.identity }
		end
		xs[order] = entry[2] - pack[1][2]
		local m = { order = order, look = look, s = spec.scale, model = Bosses.model(spec), sk = up, bones = bones, stand = STAND[look] * spec.scale,
			home = CFrame.new(xs[order], 0, entry[3] - pack[1][3]), king = entry[1] == "TrollKing" }
		m.rig = { look = look, scale = m.s, height = m.stand }
		if Bosses.isGiant(look) then
			m.giant = { kind = look, scale = m.s, height = m.stand, phase = 0.1, onStep = function(at, power)
				Creep.stomp(at, 0.75 * power, 0, true)
			end }
		else
			m.beast = Beast.actor(Instance.new("Model"), look == "boar", m.s, bones)
			m.beast.onStep = function(_, at, fast)
				if fast > 0.3 then
					Creep.paw(V3(at.X, 0, at.Z), V3(0, 0, 1), m.s, true, true)
				end
			end
		end
		list[order] = m
	end
	return list, xs
end

for _, level in ipairs(__ONLY__) do
	local act = Acts.Levels[level]
	T = Bosses.timing(true, level)
	local shout = T.roar[1] + (T.roar[2] - T.roar[1]) * 0.36
	local herd, xs = herdOf(level)
	local throne = T.throne and Throne or nil
	print("CLIP boss." .. level .. "|" .. NAMES[level])
	print("VIEW 0,3,-9 0,3,0")
	local base = __NOW + 5
	local from, to = __ACT__ and T.act[1] or T.walk[1] + 0.5, __ACT__ and T.act[2] or T.length
	local main = herd[1]
	local giant = main.giant ~= nil
	local done, jump, worst = {}, {}, 0
	local function once(key, now, at, fn)
		if now >= at and not done[key] then
			done[key] = true
			fn()
		end
	end
	local show = { s = main.s, big = giant, hit = giant and V3(0, 0, -5) or nil, floor = 0, len = 0.42, time = 0.6, cf = function()
		return CFrame.new()
	end, mouth = function()
		local m = MOUTH[main.look]
		return CFrame.new(0, main.stand + m[1] * main.s, m[2] * main.s) * CFrame.Angles(math.rad(m[3]), 0, 0)
	end }
	for f = -30, math.floor((to - from) * FPS) do
		local now = from + f / FPS
		__NOW = base + f / FPS
		if f == 0 then -- до этого кадра только разгон походки
			table.clear(bits)
		end
		local lift, side = 0, 1
		for i, at in ipairs(T.steps) do
			if now > at - 0.4 and now <= at then
				local a = (now - at + 0.4) / 0.4
				lift, side = a < 0.7 and math.sin(a / 0.7 * math.pi / 2) or 1 - (a - 0.7) / 0.3, i % 2 == 0 and 1 or -1
			end
			if giant then
				once("step" .. i, now, at, function()
					Creep.stomp(V3(side * -1.2, 0, -1), 1, 0, true)
				end)
			end
		end
		local lines = {}
		for _, m in ipairs(herd) do
			if throne then -- Стив: рамка от трона, движения свои
				local b = (now - T.walk[1]) / T.beat
				local pose, _, model = Ogre.show(math.max(b, 0))
				local body, out = Throne.boss(b) * CFrame.new(0, Ogre.HEIGHT, 0), {}
				local at = pose.Seat and Ogre.SEAT or Ogre.AT
				local still = {}
				for _, name in ipairs(Ogre.NAMES) do
					if at[name] then
						local move = pose.Body * Ogre.place(pose, name) * CFrame.new(-at[name])
						table.insert(still, name .. ",0,0,0,1,0,0,0,1,0")
						table.insert(out, name .. "," .. vec(move.Position) .. "," .. vec(move.RightVector) .. "," .. vec(move.UpVector))
					end
				end
				-- сидящий и стоящий — две модели, лишняя ждёт под песком
				for i, name in ipairs({ "Creep_Ogre", "Creep_OgreSit" }) do
					local here = name == model
					table.insert(lines, "A " .. (90 + i) .. " " .. name .. " 1 " .. frameOf(here and body or CFrame.new(0, -60, 0)) .. " " .. table.concat(here and out or still, ";"))
				end
				table.insert(lines, "T Creep_OgreCane 1 " .. frameOf(body * pose.Body * Ogre.cane(pose)))
				continue
			end
			local away = Bosses.walk(m.rig, math.clamp((now - (m.order - 1) * Bosses.WAKE_STAGGER - T.walk[1]) / (T.walk[2] - T.walk[1]), 0, 1))
			local floor = m.home * CFrame.new(0, 0, away)
			local t, w, roles = Acts.at(act, now - T.act[1], T.act[2] - T.act[1], true)
			local role = roles and roles[m.order]
			local mirror = Acts.mirror(act, m.order, xs)
			if t then
				local x, z, yaw = Acts.root(role, t, w, mirror)
				floor *= CFrame.new(x * m.s, 0, z * m.s) * CFrame.Angles(0, yaw, 0)
				for i, cue in ipairs(role.cues) do
					once(tostring(role) .. m.order .. "cue" .. i, t, cue[1], function()
						if cue[2] == "dig" then
							local foot = floor * V3(0.7 * m.s, 0, -0.8 * m.s)
							Creep.paw(V3(foot.X, 0, foot.Z), -floor.LookVector, m.s * 1.3, true, true)
						end
					end)
				end
			end
			local roar = now - shout
			local moves
			if m.giant then
				moves = Giant.act(m.giant, floor, __NOW, 1 / FPS, roar + Giant.SLAM_AT, lift, side, t and function(pose)
					return Acts.giant(role, t, w, pose)
				end)
			else
				moves = { Body = CFrame.new(0, m.stand, 0) * Beast.act(m.beast, floor * CFrame.new(0, m.stand, 0), __NOW, 1 / FPS, roar + Beast.SLAM_AT, t and function(want)
					Acts.beast(role, t, w, mirror, m.s, want)
				end) }
				for name, b in pairs(m.bones) do
					moves[name] = b[1].Transform
				end
			end
			-- места костей в осях тела стоящего существа при scale 1
			local out = {}
			local function moved(name)
				if name == "Body" then
					return CFrame.new(0, -m.stand, 0) * moves.Body
				end
				local at = CFrame.new(m.sk.at[name] * m.s)
				return moved(m.sk.up[name]) * at * (moves[name] or CFrame.identity) * at:Inverse()
			end
			table.insert(out, { "Body", moved("Body") })
			for name in pairs(m.sk.at) do
				table.insert(out, { name, moved(name) })
			end
			for i, o in ipairs(out) do
				local p = o[2].Position / m.s
				-- кость не должна скакать между кадрами
				local key, at = m.order .. o[1], floor * CFrame.new(0, m.stand, 0) * o[2]
				local tip = at * (m.sk.at[o[1]] or V3(0, 0, 0)) + at.LookVector
				if f > 0 and jump[key] then
					local d = (tip - jump[key]).Magnitude / m.s
					if d > worst then
						worst = d
						done.worst = string.format("%s %s %.2f на %.2f с", m.look, o[1], d, now - T.act[1])
					end
				end
				jump[key] = tip
				out[i] = o[1] .. "," .. vec(p) .. "," .. vec(o[2].RightVector) .. "," .. vec(o[2].UpVector)
			end
			local place = floor * CFrame.new(0, m.stand, 0)
			table.insert(lines, "A " .. m.order .. " " .. m.model .. " " .. n3(m.s) .. " " .. frameOf(place) .. " " .. table.concat(out, ";"))
			if m.king then -- корона, как в Monsters.decorate
				local at = place * moved("Head") * CFrame.new(0, 3.6, -0.85)
				local function box(size, cf)
					table.insert(lines, "P Block Metal " .. frameOf(at * cf) .. " " .. vec(size) .. " 255,200,80 0")
				end
				box(V3(1.95, 0.45, 2.05), CFrame.new())
				for _, c in ipairs({ { -1, -1 }, { 0, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }) do
					box(V3(0.35, 0.8, 0.3), CFrame.new(c[1] * 0.8, 0.5, c[2] * 0.87))
				end
			end
		end
		if throne then
			once("landed", now, T.walk[1] + throne.LAND * T.beat, function() Creep.stomp(V3(0, 0, 0), 1.2, 0, true) end)
		else
			once("gather", now, shout - 0.42, function() Creep.gather(show) end)
			once("slam", now, shout, function() Creep.slam(show) end)
			once("howl", now, shout + 0.12, function() Creep.howl(show) end)
		end
		Fx.step(__NOW)
		if f >= 0 then
			bodyFrame("x", {}, 90, "rogue", V3(0, 0, -17 - Rules.Levels[level].pack[1][3]))
			for _, line in ipairs(lines) do
				print(line)
			end
			local high, eye, look, fov = main.stand + (giant and 4 or 2.2 * main.s), nil, nil, 62
			local wide = 0
			for _, x in ipairs(xs) do
				wide = math.max(wide, math.abs(x))
			end
			local boss = V3(0, 0, now < T.walk[2] and Bosses.walk(main.rig, math.clamp((now - T.walk[1]) / (T.walk[2] - T.walk[1]), 0, 1)) or 0)
			if now < T.walk[2] + 0.02 then
				local a = math.clamp((now - T.walk[1] - 0.5) / (T.walk[2] + 0.05 - T.walk[1] - 0.5), 0, 1)
				a = a * a * (3 - 2 * a)
				eye, look = boss + V3(high * 0.35, 0.8 + a * high * 0.62, -(high * 1.15 + 4.4)), boss + V3(0, 0.5 + a * (high * 0.86 - 0.5), 0)
			elseif now < T.act[2] then
				eye, look, fov = Acts.camera(act, now - T.act[1], CFrame.new(), main.s, xs)
			elseif now < T.roar[1] - 0.15 then
				local a = math.clamp((now - T.name) / (T.roar[1] - T.name), 0, 1)
				local far = high * 1.9 + 5 + wide - a * 1.2
				eye, look = V3(-high * 0.45, 1.3, -(giant and far or math.min(far, 15 - a * 1.2))), V3(0, high * 0.42, 0)
			elseif giant then
				eye, look, fov = V3(-3, 7.6, -28), V3(0, high * 0.62 + 1, 0), 56
			else
				local far = high * 1.25 + 4.5 + wide
				eye, look, fov = V3(-far * 0.5, high * 0.8, -far), V3(0.4, high * 0.5, 0), 56
			end
			if act.sign and now < T.act[2] then -- имя кистью: N картинка середина вправо вверх размер вырез видимость кисть
				local spec, art = act.sign, Signs[level][__LANG__]
				local st = Sign.state(spec, art, now - T.act[1])
				local h = spec.height * main.s
				local base = Sign.place(spec, CFrame.new(), main.s)
				local function put(image, plane, x, y, w, hh, rot, rect, alpha, wipe, along)
					if alpha <= 0 or wipe <= 0 then
						return
					end
					local flat = base * CFrame.new(0, 0, plane) * CFrame.Angles(0, math.pi, math.rad(spec.tilt)) -- лицом к камере
					local at = flat * CFrame.new(x * h, -y * h, 0) * CFrame.Angles(0, 0, math.rad(-rot))
					print("N " .. image .. " " .. frameOf(at) .. " " .. n3(w * h) .. "," .. n3(hh * h) .. " " .. table.concat(rect, ",") .. " " .. n3(alpha) .. " " .. n3(wipe) .. " " .. along)
				end
				local _, _, back = Sign.layout(art)
				put(level .. "_back", 0.5 * main.s, 0, 0, back[1], back[2], 0, { 0, 0, 1024, 512 }, st.back.alpha, st.back.wipe, "x")
				for n, l in ipairs(st.letters) do
					put(level .. "_" .. __LANG__, 0, l.x, l.y, l.w * l.scale, l.h * l.scale, l.rot, art.letters[n].rect, l.alpha, l.wipe, "y")
				end
			end
			if throne then
				local b = (now - T.walk[1]) / T.beat
				eye, look, fov = throne.camera(b)
				if b < throne.POINT + 0.5 then
					print("T Boss_Throne 1 " .. frameOf(throne.throne(b)))
				end
				for i = 1, 4 do
					local place, moves = throne.porter(i, b)
					print("A " .. i + 10 .. " Boss_Porter " .. n3(PORTER.HEIGHT) .. " " .. frameOf(place) .. " " .. PORTER.bones(moves))
				end
			end
			camera(eye, look)
			print("V " .. vec(eye) .. " " .. vec(look) .. " " .. fov)
			dump()
		end
	end
	table.clear(bits)
	__NOW += 60
	Fx.step(__NOW)
	print("CHECK самый большой скачок кости за кадр: " .. tostring(done.worst))
end
