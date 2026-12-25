-- Клипы боссов (BossClips): слои, перетекание поз и длина. Собирает и запускает tests/bossclips.py.
-- С аргументом DUMP печатает места суставов: их tests/bossclips.py сверяет с Blender.
local Clips = require("BossClips")
local Styles = require("BossStyles")

local function check(ok, text)
	if not ok then
		error("ОШИБКА: " .. text, 0)
	end
end

for look, style in pairs(Styles) do
	local bones = {}
	for name in pairs(Clips.names(look)) do
		bones[name] = { {}, CFrame.identity, CFrame.identity }
	end
	local function clip(name, strike)
		check(Clips.length(look, name) >= (strike or 0.1), look .. ": клип " .. name .. " короче удара")
	end
	for _, key in ipairs({ "idle", "walk", "dash", "stuck", "roar", "sleep" }) do
		clip(style[key])
	end
	for _, m in pairs(style.moves) do
		clip(m.clip, m.strike)
	end
	clip("Death", style.popAt)
	for name in pairs(style.steps) do
		clip(name)
	end

	-- смена клипа не дёргает: за шаг 1/60 с сустав не поворачивается рывком
	local actor = Clips.actor(look, bones)
	actor:play(1, style.idle, 0)
	actor:step(1 / 60)
	local before = {}
	for name, b in pairs(bones) do
		before[name] = b[1].Transform
	end
	actor:play(1, style.roar, 1.2)
	actor:step(1 / 60)
	for name, b in pairs(bones) do
		local dot = b[1].Transform.LookVector:Dot(before[name].LookVector)
		check(dot > math.cos(math.rad(12)), look .. ": " .. name .. " дёрнулась при смене клипа")
	end
	for _ = 1, 30 do
		actor:play(1, style.roar, 1.2)
		actor:step(1 / 60)
	end
	local far = 0
	for name, b in pairs(bones) do
		local want = Clips.at(look, style.roar, name, 1.2)
		far = math.max(far, (b[1].Transform.Position - want.Position).Magnitude, 1 - b[1].Transform.LookVector:Dot(want.LookVector))
	end
	check(far < 1e-3, look .. ": клип не дошёл до своей позы")

	-- второй слой меняет только свои кости и отпускает их
	actor:play(2, style.idle, 0)
	for _ = 1, 30 do
		actor:step(1 / 60)
	end
	actor:play(2, nil)
	for _ = 1, 30 do
		actor:step(1 / 60)
	end
	for name, b in pairs(bones) do
		local want = Clips.at(look, style.roar, name, 1.2)
		check((b[1].Transform.LookVector - want.LookVector).Magnitude < 1e-3, look .. ": слой не отпустил " .. name)
	end
end

-- BossLife на модели-заглушке: на каждый атрибут сервера свой клип, удар на своём кадре, гибель лопает один раз
do
	local style = Styles.minotaur
	local model = Instance.new("Model")
	local root, body, hd, joint = Instance.new("Part"), Instance.new("Part"), Instance.new("Model"), Instance.new("Motor6D")
	root.Name, body.Name, hd.Name, joint.Name = "HumanoidRootPart", "Body", "HD", "Body"
	root.CFrame, body.CFrame = CFrame.new(0, 8, 0), CFrame.new(0, 8, 0)
	joint.Parent, body.Parent, root.Parent, hd.Parent, model.Parent = body, model, model, model, workspace
	for name in pairs(Clips.names("minotaur")) do
		BONES[name] = { {}, CFrame.identity, CFrame.identity }
	end
	for k, v in pairs({ Look = "minotaur", RootHeight = 8, FloorY = 0 }) do
		model:SetAttribute(k, v)
	end
	game:GetService("CollectionService"):AddTag(model, "TrialCreep")
	workspace.CurrentCamera = { CFrame = CFrame.new(0, 10, 30) }
	require("BossLife")
	local function run(seconds, move)
		for _ = 1, math.floor(seconds * 60 + 0.5) do
			__NOW += 1 / 60
			if move then
				root.CFrame += Vector3.new(0, 0, -move / 60)
			end
			game:GetService("RunService").PreSimulation:__fire(1 / 60)
		end
	end
	local function like(name, t, text) -- рука и таз стоят как в клипе
		for _, bone in ipairs({ "Hips", "ArmR", "HandR" }) do
			local want, got = Clips.at("minotaur", name, bone, t), BONES[bone][1].Transform
			check((want.LookVector - got.LookVector).Magnitude < 0.12, text .. ": " .. bone)
		end
	end
	run(1)
	like(style.idle, __NOW, "стойка")
	STOMPS = 0
	run(3, 7.3)
	check(STOMPS >= 4 and STOMPS <= 7, "за 3 секунды шага копыта стукнули " .. STOMPS .. " раз")
	for move, m in pairs(style.moves) do
		model:SetAttribute("Move", move)
		model:SetAttribute("WindupLen", 1)
		model:SetAttribute("WindupAt", __NOW)
		run(1)
		like(m.clip, m.strike, "удар " .. move .. " не на своём кадре")
		model:SetAttribute("WindupAt", nil)
		if move == "charge" then
			model:SetAttribute("DashUntil", __NOW + 1)
			run(1, 46)
			like(style.dash, __NOW, "бег тарана")
			model:SetAttribute("StunLen", 3)
			model:SetAttribute("StunUntil", __NOW + 3)
			run(1.5)
			like(style.stuck, 1.5, "застрял")
			run(1.6)
		else
			model:SetAttribute("StrikeAt", __NOW)
			run(0.3)
			like(m.clip, m.strike + 0.3, "после удара " .. move)
			run(3)
		end
		like(style.idle, __NOW, "вернулся в стойку после " .. move)
	end
	model:SetAttribute("RoarAt", __NOW)
	run(1.5)
	like(style.roar, 1.5, "рёв")
	model:SetAttribute("DieAt", __NOW)
	run(1.2)
	check(not POPPED[model], "лопнул раньше времени")
	run(0.4)
	check(POPPED[model], "не лопнул")
end

-- Робот в бою: удары на своих кадрах, лицо меняется от того, что случилось, волна, пар и брызги нарисованы там, где бьёт сервер
do
	local R, style = require("RobotRules"), Styles.robot
	local drawn = { puffs = 0, stroke = 0, blade = 0, ribbon = 0 }
	local function fine(p)
		check(p.X == p.X and p.Magnitude < 60, "эффект робота далеко от него")
	end
	FX = setmetatable({ n = function(n)
		return n
	end, isLite = function()
		return false
	end, rand = function(a, b)
		return (a + b) / 2
	end, after = function(_, f)
		f()
	end, puffs = function(o)
		fine(o.at)
		drawn.puffs += 1
	end, stroke = function(o)
		fine((o.f(0.3, 0.5)))
		drawn.stroke += 1
	end, blade = function(o)
		fine(o.a)
		fine(o.b)
		check(o.a.Y > 2 and o.b.Y > 0, "пар под песком")
		drawn.blade += 1
	end, ribbon = function(o)
		fine(o.p3)
		drawn.ribbon += 1
	end, sparks = fine, light = fine }, { __index = function(_, k)
		error("нет такой кисти: " .. tostring(k))
	end })
	table.clear(BONES)
	local model = Instance.new("Model")
	local root, body, hd, joint = Instance.new("Part"), Instance.new("Part"), Instance.new("Model"), Instance.new("Motor6D")
	root.Name, body.Name, hd.Name, joint.Name = "HumanoidRootPart", "Body", "HD", "Body"
	root.CFrame, body.CFrame = CFrame.new(0, 5.6, 0), CFrame.new(0, 5.6, 0)
	joint.Parent, body.Parent, root.Parent, hd.Parent, model.Parent = body, model, model, model, workspace
	for name in pairs(Clips.names("robot")) do
		BONES[name] = { {}, CFrame.identity, CFrame.identity }
	end
	for k, v in pairs({ Look = "robot", RootHeight = 5.6, FloorY = 0 }) do
		model:SetAttribute(k, v)
	end
	game:GetService("CollectionService"):AddTag(model, "TrialCreep")
	__C.BossLife = nil -- заглушка не сообщает о новых метках: BossLife заводится заново
	require("BossLife")
	local function run(seconds)
		for _ = 1, math.floor(seconds * 60 + 0.5) do
			__NOW += 1 / 60
			game:GetService("RunService").PreSimulation:__fire(1 / 60)
		end
	end
	local function like(name, t, bones, text)
		for _, bone in ipairs(bones) do
			local want, got = Clips.at("robot", name, bone, t), BONES[bone][1].Transform
			check(not want or (want.LookVector - got.LookVector).Magnitude < 0.12 and (want.Position - got.Position).Magnitude < 0.12, text .. ": " .. bone)
		end
	end
	local ARMS, FACE = { "ArmSaw", "Hammer", "Piston", "Ladle", "Nozzle", "Body" }, { "Jaw", "LidRT", "LidLT", "BrowR", "LipL" }
	__NOW = math.ceil(__NOW / 29.6) * 29.6
	run(1)
	like("Idle", __NOW, ARMS, "стойка робота")
	run(3.7 * 3 + 0.4 - 1)
	like("FaceWinkL", 0.4, FACE, "не подмигнул")
	run(3.7 * 4)
	like("FaceWinkR", 0.4, FACE, "не подмигнул другим глазом")
	local before = BONES.Saw[1].Transform
	run(0.1)
	check((before.UpVector - BONES.Saw[1].Transform.UpVector).Magnitude > 0.2, "пила стоит")
	for move, m in pairs(style.moves) do
		model:SetAttribute("Move", move)
		model:SetAttribute("WindupLen", 1)
		model:SetAttribute("WindupAt", __NOW)
		run(1)
		like(m.clip, m.strike, ARMS, "удар " .. move .. " не на своём кадре")
		like("FaceNarrow", 0.6, FACE, "не прищурился перед " .. move)
		model:SetAttribute("WindupAt", nil)
		model:SetAttribute("StrikeAt", __NOW)
		if move == "hammer" then
			model:SetAttribute("WaveSpot", Vector3.new(-3.9, 0, -5.3))
			model:SetAttribute("WaveCount", 2)
			model:SetAttribute("WaveAt", __NOW)
		elseif move == "ladle" then
			model:SetAttribute("LavaSpots", "0.0,0.2,-14.0;11.0,0.2,-11.0")
			model:SetAttribute("LavaAt", __NOW)
		end
		run(1.2)
		local key = move == "saw" and "LandAt" or "MissAt"
		model:SetAttribute(key, __NOW)
		run(0.4)
		like(move == "saw" and "FaceSmirk" or "FaceSurprise", 0.4, FACE, "лицо после " .. move)
		run(3)
	end
	check(drawn.stroke == 4 and drawn.ribbon == 2 and drawn.blade > 12, "волна, брызги или пар не нарисованы")
	drawn.puffs = 0
	model:SetAttribute("OverheatAt", __NOW)
	run(1)
	like("FaceSurprise", 0.5, FACE, "лицо перегрева")
	check(drawn.puffs > 15, "перегрелся без пара")
	run(3)
	model:SetAttribute("RoarAt", __NOW)
	run(1)
	like("FaceRage", 1, FACE, "лицо ярости")
	like("Rage", 1, ARMS, "ярость")
	run(2)
	like("FaceAngry", __NOW, FACE, "после ярости лицо не злое")
	model:SetAttribute("DieAt", __NOW)
	run(1.7)
	check(POPPED[model], "робот не лопнул")
end

-- Выход робота: катится шаром, встаёт ровно, подмигивает, к бою возвращается в стойку, под пол не уходит
do
	local Puppet, Bosses, Acts = require("BossPuppet"), require("Bosses"), require("BossActs")
	local rest, style, act, T = DATA.robot.rest, Styles.robot, Acts.Looks.robot, Bosses.Own[7]
	local bones, order, seen = {}, {}, {}
	for name in pairs(Clips.names("robot")) do
		bones[name] = { {}, CFrame.identity, CFrame.identity }
	end
	local rig, pup = { look = "robot", scale = 1, height = 5.6 }, { actor = Clips.actor("robot", bones), height = 5.6 }
	local shout = T.roar[1] + (T.roar[2] - T.roar[1]) * 0.36
	local last, wink, rolled, flat = nil, false, 0, false
	pup.ground, pup.away = CFrame.new(), 0
	for f = 0, math.floor((T.length - T.walk[1]) * 60) do
		local t = T.walk[1] + f / 60
		local a = math.clamp((t - T.walk[1]) / (T.walk[2] - T.walk[1]), 0, 1)
		local away = Bosses.walk(rig, a)
		local at, _, roles = Acts.at(act, t - T.act[1], T.act[2] - T.act[1], true)
		local info = { a = a, speed = math.abs(away - (last or away)) * 60, role = roles and roles[1], t = at, shout = t - shout, left = T.length - t, now = t, dt = 1 / 60 }
		last = away
		pup.away, pup.ground = away, CFrame.new(0, 0, away)
		local was = (bones.Body[1].Transform or CFrame.identity).UpVector
		Puppet.step(pup, style, info, function() end)
		if not seen[pup.shown] then
			seen[pup.shown] = true
			table.insert(order, pup.shown)
		end
		local tilt = bones.Body[1].Transform.UpVector
		if pup.shown == "Roll" then
			rolled += math.deg(math.acos(math.clamp(was:Dot(tilt), -1, 1)))
			flat = tilt.Y > 0.98
		end
		local lid = Clips.at("robot", "FaceWinkL", "LidLT", 0.4)
		wink = wink or pup.shown == "Unpack" and (bones.LidLT[1].Transform.LookVector - lid.LookVector).Magnitude < 0.1
		local function place(name)
			local r = rest[name]
			local p = CFrame.new(r[2], r[3], r[4])
			return (r[1] ~= "" and place(r[1]) or CFrame.identity) * p * bones[name][1].Transform * p:Inverse()
		end
		for name, r in pairs(rest) do
			check((place(name) * Vector3.new(r[2], r[3], r[4])).Y > -0.3, name .. " под полом, " .. pup.shown)
		end
	end
	check(flat and rolled > 540, "не докатился ровно")
	check(wink, "в сценке не подмигнул")
	check(pup.shown == style.idle, "робот к бою не вернулся в стойку")
	print("показ робота: " .. table.concat(order, " ") .. string.format(", прокатился на %.1f оборота", rolled / 360))
end

-- Выход могильщика: под песком, пока «идёт», сценка 1:1 со временем, свет держится за кости и не вылезает раньше рук
do
	local Puppet, Bosses, Acts = require("BossPuppet"), require("Bosses"), require("BossActs")
	local style, act, T = Styles.gravedigger, Acts.Looks.gravedigger, Bosses.Own[2]
	local drawn = { puffs = 0, chunks = 0 }
	FX = setmetatable({ TEX = {}, n = function(n)
		return n
	end, isLite = function()
		return false
	end, rand = function(a, b)
		return (a + b) / 2
	end, after = function(_, f)
		f()
	end, puffs = function(o)
		check(o.at.X == o.at.X and o.at.Magnitude < 40, "пыль далеко")
		drawn.puffs += 1
	end, chunks = function(o)
		check(o.center.X == o.center.X and o.center.Magnitude < 40, "комья далеко")
		drawn.chunks += 1
	end, light = function() end }, { __index = function(_, k)
		error("нет такой кисти: " .. tostring(k))
	end })
	local bones, order, seen = {}, {}, {}
	for name in pairs(Clips.names("gravedigger")) do
		bones[name] = { {}, CFrame.identity, CFrame.identity }
	end
	local rig = { look = "gravedigger", scale = 1, height = 5.5 }
	local holder = Instance.new("Model")
	local pup = { actor = Clips.actor("gravedigger", bones), height = 5.5, holder = holder, ground = CFrame.new(), away = 0 }
	local shout = T.roar[1] + (T.roar[2] - T.roar[1]) * 0.36
	local taped, high = 0, 0
	for f = 0, math.floor((T.length - T.walk[1]) * 60) do
		local t = T.walk[1] + f / 60
		__NOW = t
		local a = math.clamp((t - T.walk[1]) / (T.walk[2] - T.walk[1]), 0, 1)
		check(Bosses.walk(rig, a) == 0, "могильщик не ходит от ворот")
		local at, _, roles = Acts.at(act, t - T.act[1], T.act[2] - T.act[1], true)
		Puppet.step(pup, style, { a = a, speed = 0, role = roles and roles[1], t = at, shout = t - shout, left = T.length - t, now = t, dt = 1 / 60 }, function() end)
		if not seen[pup.shown] then
			seen[pup.shown] = true
			table.insert(order, pup.shown)
		end
		local kit, clip = pup.kit, t - T.act[1]
		if clip > 0.05 and clip < 11.1 then
			check(math.abs(pup.shownAt - clip) < 0.03, string.format("клип сбился на %.2f с: %.2f", clip, pup.shownAt))
		end
		if not kit then
			check(f == 0, "нет света")
			continue
		elseif clip < 0 then
			check(kit.lamp.CFrame.Y < 0 and kit.light.Brightness == 0 and kit.eyes[1].Transparency == 1, "свет до выхода")
		end
		if clip > 3 then
			check(kit.lamp.CFrame.Y > 0 and kit.light.Brightness > 0.5, string.format("фонарь не горит на %.2f с", clip))
			check(kit.lamp.CFrame.Position.Magnitude < 12, "фонарь улетел")
		end
		taped += kit.tape.Transparency == 0 and 1 / 60 or 0
		if kit.tape.Transparency == 0 then
			check(kit.tape.Size.Z < 6 and kit.tape.CFrame.Y > 3, "лента не в руках")
		end
		high = math.max(high, kit.flame.CFrame.Y)
	end
	check(table.concat(order, " ") == "GraveRise Idle RaiseBones", "порядок показа: " .. table.concat(order, " "))
	check(math.abs(taped - 1.36) < 0.1 and high > 9 and high < 10.5, string.format("лента %.2f с, свеча на %.1f", taped, high))
	check(drawn.chunks >= 12 and drawn.puffs > 20, "земля не летит")
	check(pup.shown == style.idle, "к бою не вернулся в стойку")
	print("показ могильщика: " .. table.concat(order, " "))

	-- бой: на каждый приём свой клип, земля и яма рисуются, гибель гасит фонарь
	local folder = Instance.new("Model")
	local root = Instance.new("Part")
	root.CFrame = CFrame.new(0, 5.5, 0)
	local st = { model = folder, root = root, yaw = 0, height = 5.5, actor = Clips.actor("gravedigger", bones) }
	folder:SetAttribute("Waking", 1)
	style.also(st, __NOW, 1 / 60)
	check(st.kit == nil, "свет на спрятанной модели")
	folder:SetAttribute("Waking", nil)
	local function run(name, from, seconds)
		for i = 1, seconds * 60 do
			__NOW += 1 / 60
			st.actor:play(1, name, from + i / 60, 0.1)
			style.also(st, __NOW, 1 / 60)
			st.actor:step(1 / 60)
		end
	end
	run("Idle", 0, 1)
	check(st.kit.light.Brightness > 2 and st.kit.eyes[1].Transparency == 0, "в бою темно")
	folder:SetAttribute("PitSpot", Vector3.new(0, 0.15, -12))
	for move, m in pairs(style.moves) do
		drawn.chunks = 0
		folder:SetAttribute("Move", move)
		folder:SetAttribute("WindupAt", __NOW)
		run(m.clip, 0, m.strike)
		folder:SetAttribute("WindupAt", nil)
		folder:SetAttribute("StrikeAt", __NOW)
		if move == "pit" then
			folder:SetAttribute("PitAt", __NOW)
		end
		run(m.clip, m.strike, 0.5)
		check(move == "slap" or drawn.chunks >= 5, "земля не летит: " .. move)
	end
	folder:SetAttribute("RoarAt", __NOW)
	run("RaiseBones", 0, 2)
	folder:SetAttribute("DieAt", __NOW)
	run("Death", 0, 1.35)
	check(st.kit.light.Brightness < 0.1 and st.kit.flame.Transparency == 1, "после гибели фонарь горит")
end

-- Выход из ворот: бежит, переходит на шаг, сценка, рёв. Ноги идут с той же скоростью, что и тело, позы не скачут
do
	local Puppet, Bosses, Acts = require("BossPuppet"), require("Bosses"), require("BossActs")
	local rest = DATA.minotaur.rest
	local style, act, T = Styles.minotaur, Acts.Looks.minotaur, Bosses.timing(true, 8)
	local bones = {}
	for name in pairs(Clips.names("minotaur")) do
		bones[name] = { {}, CFrame.identity, CFrame.identity }
	end
	local rig = { look = "minotaur", scale = 1, height = 8 }
	local pup = { actor = Clips.actor("minotaur", bones), height = 8 }
	local shout = T.roar[1] + (T.roar[2] - T.roar[1]) * 0.36
	local seen, order, falls, last, before, worst, slide = {}, {}, 0, nil, nil, 0, 0
	for f = 0, math.floor((T.length - T.walk[1]) * 60) do
		local t = T.walk[1] + f / 60
		local a = math.clamp((t - T.walk[1]) / (T.walk[2] - T.walk[1]), 0, 1)
		local away = Bosses.walk(rig, a)
		local at, _, roles = Acts.at(act, t - T.act[1], T.act[2] - T.act[1], true)
		local info = { a = a, speed = math.abs(away - (last or away)) * 60, role = roles and roles[1], t = at, shout = t - shout, left = T.length - t, now = t, dt = 1 / 60 }
		last = away
		Puppet.step(pup, style, info, function()
			falls += 1
		end)
		if not seen[pup.shown] then
			seen[pup.shown] = true
			table.insert(order, pup.shown)
		end
		if a > 0.05 and a < 0.85 then -- скорость ног против скорости тела
			local pace = pup.shown == style.dash and style.runPace or style.pace
			slide = math.max(slide, math.abs(info.speed / pace - math.clamp(info.speed / pace, 0.4, 1.8)))
		end
		local places = {}
		local function place(name)
			if not places[name] then
				local r = rest[name]
				local p = CFrame.new(r[2], r[3], r[4])
				places[name] = (r[1] ~= "" and place(r[1]) or CFrame.identity) * p * bones[name][1].Transform * p:Inverse()
			end
			return places[name]
		end
		local tips = {}
		for name, r in pairs(rest) do
			tips[name] = place(name) * Vector3.new(r[2], r[3], r[4])
			check(tips[name].Y > -0.6, string.format("%s под полом на %.2f с (%s)", name, t, pup.shown))
			-- первые 0,3 с он ещё в темноте за воротами. Колено и копыто в беге и правда летят до 2,5 стада за кадр
			if before and t > T.walk[1] + 0.3 and (tips[name] - before[name]).Magnitude > worst then
				worst = (tips[name] - before[name]).Magnitude
				seen.worst = string.format("%s на %.2f с, %s", name, t, pup.shown)
			end
		end
		before = tips
	end
	check(table.concat(order, " ") == "Idle ChargeRun Walk Rise Kneel ChargeWindup RageRoar", "порядок показа: " .. table.concat(order, " "))
	check(worst < 3, "рывок за кадр " .. worst .. ": " .. tostring(seen.worst))
	check(slide < 0.01, "ноги не успевают за телом: " .. slide)
	check(falls >= 8 and falls <= 24, "стук копыт за показ: " .. falls)
	check(pup.shown == style.idle, "к бою не вернулся в стойку")
	print(string.format("показ минотавра: копыта %d раз, быстрее всего %.2f стада за кадр (%s)", falls, worst, seen.worst))
end

-- Почерк «Лабиринт»: все виды показа рисуются, линии лежат рядом с боссом и на песке
do
	local drawn = 0
	local function near(p)
		check(p.X == p.X and p.Magnitude < 25, "эффект далеко от босса")
		drawn += 1
	end
	table.clear(FX)
	FX = setmetatable({ TEX = {}, n = function(n)
		return n
	end, isLite = function()
		return false
	end, after = function(_, f)
		f()
	end, blade = function(o)
		near(o.a)
		near(o.b)
		check(o.a.Y < 1 and o.b.Y < 1, "ход лабиринта не на песке")
	end, sparks = near, puffs = function(o)
		near(o.at)
	end }, { __index = function()
		return function()
			drawn += 1
		end
	end })
	local BossFx = require("BossFx")
	local fx = BossFx.of(8, "minotaur")
	check(fx ~= BossFx.of(8) and BossFx.of(nil, "minotaur") == nil, "почерк выбран не тот")
	local function ground(p)
		return Vector3.new(p.X, 0, p.Z)
	end
	local c = { at = Vector3.new(0, 0, -5), cf = CFrame.new(), size = 1.35, ground = ground, mouth = function()
		return CFrame.new(0, 12, -4)
	end }
	for _, name in ipairs({ "gather", "slam", "howl" }) do
		fx[name](c)
	end
	fx.step(c.at, 0.5)
	fx.hit(c.at, 1.3, c.cf)
	for _, kind in ipairs({ "charge", "slam", "sweep" }) do
		fx.zone(kind, { center = c.at, cf = c.cf, ground = ground, radius = 8, size = Vector3.new(4, 1, 20) })
	end
	check(drawn > 60, "лабиринт не нарисован")
end

local rest = DATA.minotaur.rest
for _, q in ipairs(DUMP) do
	local at = {}
	local function place(name)
		if not at[name] then
			local r = rest[name]
			local p = CFrame.new(r[2], r[3], r[4])
			at[name] = (r[1] ~= "" and place(r[1]) or CFrame.identity) * p * Clips.at("minotaur", q[1], name, q[2]) * p:Inverse()
		end
		return at[name]
	end
	for name, r in pairs(rest) do
		local cf = place(name)
		local p, l = cf * Vector3.new(r[2], r[3], r[4]), cf.LookVector
		print("@", q[1], q[2], name, p.X, p.Y, p.Z, l.X, l.Y, l.Z)
	end
end
print("клипы боссов: всё верно")
