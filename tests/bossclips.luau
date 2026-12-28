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
	clip(style.death or "Death", style.popAt)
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
		check(o.a.Y > 0.3 and o.b.Y > 0.3, "пар под песком")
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
	do -- идёт за героем по кругу: опорная ступня стоит на песке
		local home, rest, prev = root.CFrame, Clips.rest("robot"), {}
		local sum, n = 0, 0
		for i = 1, 240 do
			root.CFrame = root.CFrame * CFrame.Angles(0, 9.5 / 10 / 60, 0) * CFrame.new(0, 0, -9.5 / 60)
			run(1 / 60)
			local look = root.CFrame.LookVector
			local yaw = math.atan2(-look.X, -look.Z) -- на ходу тело повёрнуто как корень
			for _, bone in ipairs({ "FootR", "FootL" }) do
				local r = rest[bone]
				local p = (CFrame.new(root.Position.X, 0, root.Position.Z) * CFrame.Angles(0, yaw, 0) * CFrame.new(r[2], 0, r[4]) * BONES[bone][1].Transform).Position
				if i > 60 and p.Y < 0.001 and prev[bone] and prev[bone].Y < 0.001 then
					sum += (p - prev[bone]).Magnitude * 60
					n += 1
				end
				prev[bone] = p
			end
		end
		print(string.format("робот в бою идёт по кругу: занос ступни %.2f студа в секунду, кадров %d", sum / n, n))
		check(n > 100 and sum / n < 0.6, "ступни робота скользят в бою")
		root.CFrame = home
		run(1)
	end
	local hero = Instance.new("Part")
	hero.Name = "HumanoidRootPart"
	hero.Position = Vector3.new(root.Position.X - 3.9, 3, root.Position.Z - 5.3 - 8)
	local char = Instance.new("Model")
	hero.Parent = char
	local players = game:GetService("Players")
	local was = players.LocalPlayer
	rawset(players, "LocalPlayer", { Character = char })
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
			local sign = hero:FindFirstChild("JumpSign") -- вблизи знак прыжка виден ещё до удара
			check(sign and sign.Arrow.TextTransparency == 0, "нет яркого знака до удара")
			model:SetAttribute("WaveSpot", Vector3.new(-3.9, 0, -5.3))
			model:SetAttribute("WaveCount", 2)
			model:SetAttribute("WaveAt", __NOW)
		elseif move == "ladle" then
			model:SetAttribute("LavaSpots", "0.0,0.2,-14.0;11.0,0.2,-11.0")
			model:SetAttribute("LavaAt", __NOW)
		end
		if move == "hammer" then -- две волны: перед каждой знак становится ярким, после них его нет
			local bright, was = 0, false
			for _ = 1, 72 do
				run(1 / 60)
				local sign = hero:FindFirstChild("JumpSign")
				local now = sign ~= nil and sign.Arrow.TextTransparency == 0
				bright += now and not was and 1 or 0
				was = now
				check(#hero:GetChildren() <= 1, "знаков больше одного")
			end
			check(bright == 2 and #hero:GetChildren() == 0, "знак прыжка загорался " .. bright .. " раз, а волн две, или остался висеть")
		else
			run(1.2)
		end
		local key = move == "saw" and "LandAt" or "MissAt"
		model:SetAttribute(key, __NOW)
		run(0.4)
		like(move == "saw" and "FaceSmirk" or "FaceSurprise", 0.4, FACE, "лицо после " .. move)
		run(3)
	end
	do -- ушёл с Арены посреди замаха: робота убрали, знак гаснет сразу
		model:SetAttribute("Move", "hammer")
		model:SetAttribute("WindupAt", __NOW)
		run(0.4)
		check(#hero:GetChildren() == 1 and hero.JumpSign.Arrow.TextTransparency > 0.3, "знак не появился бледным заранее")
		local home = model.Parent
		model.Parent = nil
		model.AncestryChanged:__fire()
		check(#hero:GetChildren() == 0, "ушёл с Арены, а знак висит")
		model.Parent = home
		model:SetAttribute("WindupAt", nil)
		run(3)
	end
	rawset(players, "LocalPlayer", was)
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

-- Выход могильщика: бредёт из темноты за воротами шагом клипа, сценка 1:1 со временем, фонарь разгорается в глубине хода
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
		check(o.at.X == o.at.X and o.at.Magnitude < 80, "пыль далеко")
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
	local high, last, jumps, glowed, slid, chewed, spat = 0, nil, 0, nil, 0, 0, nil
	for f = 0, math.floor((T.length - T.walk[1]) * 60) do
		local t = T.walk[1] + f / 60
		__NOW = t
		local a = math.clamp((t - T.walk[1]) / (T.walk[2] - T.walk[1]), 0, 1)
		local away = Bosses.walk(rig, a)
		local speed = last and (last - away) * 60 or 0
		check(speed > -1e-6, "пятится")
		if speed > 7 then -- только на склейке планов
			jumps += 1
			check(math.abs(t - T.act[1]) < 0.05, string.format("скачок не на склейке: %.2f с", t - T.walk[1]))
		elseif a < 1 and f > 1 then
			slid = math.max(slid, speed)
		end
		last, pup.away, pup.ground = away, away, CFrame.new(0, 0, away)
		local at, _, roles = Acts.at(act, t - T.act[1], T.act[2] - T.act[1], true)
		Puppet.step(pup, style, { a = a, speed = speed, role = roles and roles[1], t = at, shout = t - shout, left = T.length - t, now = t, dt = 1 / 60 }, function() end)
		if not seen[pup.shown] then
			seen[pup.shown] = true
			table.insert(order, pup.shown)
		end
		local kit, clip = pup.kit, t - T.act[1]
		if clip > 0.05 and clip < 6.3 then
			check(math.abs(pup.shownAt - clip) < 0.03, string.format("клип сбился на %.2f с: %.2f", clip, pup.shownAt))
		end
		if not kit then
			check(f == 0, "нет света")
			continue
		elseif f <= 2 then
			check(kit.light.Brightness < 0.1 and kit.eyes[1].Transparency > 0.9, "свет до выхода")
		end
		glowed = glowed or kit.light.Brightness > 0.5 and t
		if t > T.gate[2] then
			check(kit.lamp.CFrame.Y > 0 and kit.light.Brightness > 0.5, string.format("фонарь не горит на %.2f с", clip))
			check((kit.lamp.CFrame.Position - pup.ground.Position).Magnitude < 12, "фонарь улетел")
		end
		local jaw = pup.actor.now.Jaw
		chewed = math.max(chewed, jaw and jaw.Position.Magnitude or 0)
		if clip > 1.7 and clip < 2.1 and drawn.chunks > 0 then
			spat = spat or clip
		end
		high = math.max(high, kit.flame.CFrame.Y)
	end
	check(jumps == 1 and math.abs(slid - 4.8) < 0.05 and last == 0, string.format("шаг: склеек %d, быстрее всего %.2f, остаток %.1f", jumps, slid, last))
	check(glowed and glowed > T.gate[1] and glowed < T.gate[2], "фонарь загорелся не за открывающимися створками")
	check(chewed > 0.08 and spat and math.abs(spat - 1.83) < 0.05, string.format("слюна: челюсть %.2f, плевок %s", chewed, tostring(spat)))
	local want = Bosses.timing(true, 2)
	check(want.gate[2] <= want.walk[1] + 2.2, "створки ещё закрыты, а он уже идёт")
	check(table.concat(order, " ") == "Idle Walk GraveSpit RaiseBones", "порядок показа: " .. table.concat(order, " "))
	check(high > 9 and high < 10.5, string.format("свеча на %.1f", high))
	check(drawn.chunks >= 4 and drawn.puffs > 20, "земля не летит")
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

-- Ходячий город: полёт, посадка и ярость на своих клипах; окна и купол сидят на костях; ракеты долетают до кругов; лишних деталей не остаётся
do
	local R, City = require("CityRules"), require("CityFx")
	local count = {}
	local function fine(p)
		check(p.X == p.X and p.Magnitude < 90, "эффект города далеко от него")
	end
	table.clear(FX)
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
		count.puffs = (count.puffs or 0) + 1
	end, stroke = function(o)
		fine((o.f(0.3, 0.5)))
		count.stroke = (count.stroke or 0) + 1
	end, ring = function(o)
		fine(o.center)
		count.ring = (count.ring or 0) + 1
	end, sparks = fine, light = fine }, { __index = function(_, k)
		error("нет такой кисти: " .. tostring(k))
	end })
	-- готовые модели: девять кусков окон без имён, как бывает после загрузки
	local store = Instance.new("Folder")
	store.Name = "WeaponModels"
	store.Parent = game:GetService("ReplicatedStorage")
	local function template(name, list)
		local m = Instance.new("Model")
		m.Name = name
		for _, at in ipairs(list) do
			local p = Instance.new("Part")
			p.CFrame, p.Parent = CFrame.new(at), m
		end
		m.Parent = store
	end
	template("City_Windows", { Vector3.new(2.7, 2.5, 0.2), Vector3.new(-2.7, 2.5, 0.2), Vector3.new(2, 5, 0), Vector3.new(-2, 5, 0), Vector3.new(8.4, 7.5, 0),
		Vector3.new(-8.4, 7.5, 0), Vector3.new(-1, 10.6, 0.4), Vector3.new(4.8, 10.8, 0), Vector3.new(-4.8, 10.8, 0) })
	template("City_Drone", { Vector3.zero })
	template("City_Rocket", { Vector3.zero })

	for _, m in ipairs(game:GetService("CollectionService"):GetTagged("TrialCreep")) do
		m.Parent = nil -- боссы прежних проверок: новый BossLife взял бы и их, а кости тут на всех одни
	end
	table.clear(BONES)
	local arena, model = Instance.new("Folder"), Instance.new("Model")
	arena.Parent = workspace
	local root, body, hd, joint, mesh = Instance.new("Part"), Instance.new("Part"), Instance.new("Model"), Instance.new("Motor6D"), Instance.new("Part")
	root.Name, body.Name, hd.Name, joint.Name, mesh.Name = "HumanoidRootPart", "Body", "HD", "Body", "Mesh"
	root.CFrame, body.CFrame, mesh.CFrame = CFrame.new(0, 9, 0), CFrame.new(0, 9, 0), CFrame.new(0.04, 8.5, 0)
	joint.Parent, mesh.Parent, body.Parent, root.Parent, hd.Parent, model.Parent = body, hd, model, model, model, arena
	for name in pairs(Clips.names("city")) do
		BONES[name] = { {}, CFrame.identity, CFrame.identity }
	end
	for k, v in pairs({ Look = "city", RootHeight = 9, FloorY = 0, Waking = 1 }) do
		model:SetAttribute(k, v)
	end
	game:GetService("CollectionService"):AddTag(model, "TrialCreep")
	__C.BossLife = nil
	require("BossLife")
	local function run(seconds)
		for _ = 1, math.floor(seconds * 60 + 0.5) do
			__NOW += 1 / 60
			game:GetService("RunService").PreSimulation:__fire(1 / 60)
		end
	end
	local function like(name, t, text)
		for _, bone in ipairs({ "Body", "ArmR", "ForeR", "ThighL", "Root" }) do
			local want, got = Clips.at("city", name, bone, t), BONES[bone][1].Transform
			if want and bone == "Root" then -- высоту полёта CityFx убавляет
				want = CFrame.new(0, want.Position.Y * (R.UP / R.CLIP_UP - 1), 0) * want
			end
			check(not want or (want.LookVector - got.LookVector).Magnitude < 0.1 and (want.Position - got.Position).Magnitude < 0.3, text .. ": " .. bone)
		end
	end
	run(0.2)
	check(not hd:FindFirstChild("CityWear"), "окна надеты, пока модель спрятана")
	model:SetAttribute("Waking", nil)
	run(0.5)
	local wear = hd:FindFirstChild("CityWear")
	check(wear and #wear:GetChildren() == 12, "окна или купол не надеты")
	local lit = 0
	for _, p in ipairs(wear:GetChildren()) do
		local w = p:FindFirstChildWhichIsA("Weld")
		check(w and w.Part0 == mesh, "деталь города не приварена")
		lit += p.Material == Enum.Material.Neon and p.Color.R > 0.9 and 1 or 0
	end
	check(lit >= 9, "окна не горят: " .. lit)
	for move, m in pairs(Styles.city.moves) do
		model:SetAttribute("Move", move)
		model:SetAttribute("WindupLen", 1)
		model:SetAttribute("WindupAt", __NOW)
		run(1)
		like(m.clip, m.strike, "удар " .. move .. " не на своём кадре")
		model:SetAttribute("WindupAt", nil)
		model:SetAttribute("StrikeAt", __NOW)
		if move == "stomp" then
			model:SetAttribute("WaveSpot", Vector3.new(-2.9, 0, -1.6))
			model:SetAttribute("WaveGap", 30)
			model:SetAttribute("WaveAt", __NOW)
		end
		run(5)
		like("Idle", __NOW, "не вернулся в стойку после " .. move)
	end
	check(count.stroke == R.GAPS * 2, "кольцо топота не нарисовано")
	local quiet = #wear:GetChildren()

	model:SetAttribute("RoarAt", __NOW)
	run(1)
	like("RageCrack", 1, "купол трескается")
	check(#wear:GetChildren() > quiet + 8, "трещин на куполе нет")
	run(2)
	quiet = #wear:GetChildren()

	-- взлёт: два наводчика, залп, одного сбили
	local drones = {}
	for i = 1, 2 do
		local d = Instance.new("Model")
		d.Name = "CityDrone"
		d:SetAttribute("Center", Vector3.zero)
		d:SetAttribute("From", __NOW)
		d:SetAttribute("Index", i)
		d.Parent = arena
		drones[i] = d
	end
	model:SetAttribute("Immune", true)
	model:SetAttribute("TakeOffAt", __NOW)
	run(1.9)
	like("TakeOff", 1.9, "взлёт")
	check(math.abs(BONES.Root[1].Transform.Position.Y - R.UP) < 1, "высота полёта " .. BONES.Root[1].Transform.Position.Y)
	check(#wear:GetChildren() == quiet + 4, "наводчики не видны")
	run(0.1)
	model:SetAttribute("VolleySpots", "0.0,-20.0;12.0,-14.0;-12.0,-14.0;8.0,10.0;-9.0,12.0;20.0,4.0;-20.0,2.0;3.0,24.0")
	model:SetAttribute("VolleyAt", __NOW)
	run(0.4)
	like("FlyVolley", 0.4, "залп")
	check(#wear:GetChildren() == quiet + 12, "ракет в залпе " .. #wear:GetChildren() - quiet - 4)
	count.ring = 0
	run(1.3)
	check(#wear:GetChildren() == quiet + 4 and count.ring == 8, "ракеты не долетели: взрывов " .. count.ring)
	drones[1]:Destroy()
	run(0.4)
	check(#wear:GetChildren() == quiet + 2, "сбитый наводчик ещё виден")
	drones[2]:Destroy()
	model:SetAttribute("DownAt", __NOW)
	run(1)
	like("Land", 1, "посадка")
	check(#wear:GetChildren() == quiet, "после посадки остались лишние детали: " .. #wear:GetChildren() - quiet)
	run(2)
	like("Overheat", 1.6, "перегрев")
	run(3.2)
	like("GetUp", 0.8, "встаёт")
	run(2)
	like("Idle", __NOW, "после полёта не в стойке")
	model:SetAttribute("DieAt", __NOW)
	run(1.2)
	like("Death", 1.2 * Styles.city.dieRate, "гибель")
	check(not POPPED[model], "город лопнул раньше времени")
	run(0.2)
	check(POPPED[model], "город не лопнул до того, как сервер его убрал")
	model.Parent = nil

	-- выход: темно, окна загораются от шагов, маяк и удар возвращают свет; к бою он в стойке
	local Puppet, Bosses, Acts = require("BossPuppet"), require("Bosses"), require("BossActs")
	local T, act = Bosses.Own[10], Acts.Looks.city
	local bones = {}
	for name in pairs(Clips.names("city")) do
		bones[name] = { {}, CFrame.identity, CFrame.identity }
	end
	local hd2 = Instance.new("Model")
	local skin = Instance.new("Part")
	skin.Parent = hd2
	local rig, pup = { look = "city", scale = 1, height = 9 }, { actor = Clips.actor("city", bones), height = 9, hd = hd2 }
	local shout = T.roar[1] + (T.roar[2] - T.roar[1]) * 0.36
	local seen, order, last, darkest, falls, half, beams = {}, {}, nil, 0, 0, nil, 0
	for f = 0, math.floor((T.length - T.walk[1]) * 60) do
		local t = T.walk[1] + f / 60
		local a = math.clamp((t - T.walk[1]) / (T.walk[2] - T.walk[1]), 0, 1)
		local away = Bosses.walk(rig, a)
		local at, _, roles = Acts.at(act, t - T.act[1], T.act[2] - T.act[1], true)
		pup.away, pup.ground = away, CFrame.new(0, 0, away)
		Puppet.step(pup, Styles.city, { a = a, speed = math.abs(away - (last or away)) * 60, role = roles and roles[1], t = at, shout = t - shout, left = T.length - t, now = t, dt = 1 / 60 }, function()
			falls += 1
		end)
		last = away
		darkest = math.max(darkest, DUSK)
		if not seen[pup.shown] then
			seen[pup.shown] = true
			table.insert(order, pup.shown)
		end
		if not half and a > 0.45 then
			half = 0
			for _, w in ipairs(pup.windows) do
				half += w.level > 0.5 and 1 or 0
			end
		end
		if pup.beam and pup.beam[2].Transparency < 0.7 then -- за стеклом купола прозрачное не видно: там луч сплошной, от самой лампы
			local neck, lamp = pup.beam[4], pup.lamp.Position
			local tip = neck.CFrame * Vector3.new(0, 0, -neck.Size.Z / 2)
			check(neck.Transparency == 0 and (neck.CFrame * Vector3.new(0, 0, neck.Size.Z / 2) - lamp).Magnitude < 0.05, "луч оторван от лампы")
			check((tip - pup.glass.Position).Magnitude > 2.49, "сплошной кусок луча кончается под стеклом")
		end
		beams += pup.beam and pup.beam[1].Transparency < 0.7 and 1 or 0
		local place = Clips.places(pup.actor)
		for name, r in pairs(DATA.city.rest) do
			check((place[name] * Vector3.new(r[2], r[3], r[4])).Y > -0.5, name .. " под полом, " .. pup.shown)
		end
		check((pup.lamp.Position - pup.ground * place.Dome * Vector3.new(0, 16.66, 0.74)).Magnitude < 0.01, "маяк не на куполе")
	end
	check(table.concat(order, " ") == "Idle Walk Awake Stomp", "порядок выхода города: " .. table.concat(order, " "))
	check(darkest > 0.99 and DUSK == 0, "свет: темнее всего " .. darkest .. ", в конце " .. DUSK)
	check(half >= 2 and half <= 7, "на полпути горит окон: " .. tostring(half))
	check(beams > 120, "луч маяка на выходе не виден")
	check(falls >= 9 and falls <= 14 and pup.shown == "Idle", "шагов " .. falls)
	DUSK = 1
	City.leave()
	check(DUSK == 0, "после показа осталось темно")
	print(string.format("город: выход %s, шагов %d, на полпути окон %d", table.concat(order, " "), falls, half))
	store:Destroy()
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
-- Ступни робота на песке: прямо и по кругу. Возвращает средний занос опорной ступни, стадов в секунду
do
	local Feet, style = require("BossFeet"), require("BossStyles").robot
	local rest, len, DT = Clips.rest("robot"), Clips.length("robot", "Walk"), 1 / 60
	local function slip(speed, radius, plant)
		local actor, state = Clips.actor("robot", {}), {}
		local at, phase, last = CFrame.identity, 0, {}
		local sum, n, most = 0, 0, 0
		for i = 1, 600 do
			at = at * CFrame.Angles(0, speed / radius * DT, 0) * CFrame.new(0, 0, -speed * DT)
			phase = (phase + DT * speed / style.pace / len) % 1
			actor:play(1, "Walk", phase * len, 0.2)
			actor:step(DT, plant and function(pose)
				Feet.plant(state, style.feet, rest, pose, at, phase)
			end)
			for bone, from in pairs(style.feet) do
				local r, u = rest[bone], (phase - from) % 1
				local p = (at * CFrame.new(r[2], 0, r[4]) * actor.now[bone]).Position
				local q = last[bone]
				if i > 60 and q and u < 0.5 and q[2] < u then
					sum += (Vector3.new(p.X, 0, p.Z) - Vector3.new(q[1].X, 0, q[1].Z)).Magnitude / DT
					n += 1
				end
				if state[bone] then
					most = math.max(most, state[bone].off.Magnitude)
				end
				assert(p.X == p.X and p.Y > -0.3, "ступня пропала или ушла в песок")
				last[bone] = { p, u }
			end
		end
		return sum / n, most
	end
	for _, r in ipairs({ 1e6, 20, 10, 6 }) do
		local was, now = slip(9.5, r, false), { slip(9.5, r, true) }
		print(string.format("ступни робота, радиус %g: занос %.2f, с опорой %.2f, отставание до %.2f", r, was, now[1], now[2]))
		assert(now[1] < 0.3, "ступни робота скользят")
	end
end

-- Труппа: выход по музыке (кто где, что рисуется, камера не скачет внутри плана) и огонь в бою
do
	local Show, Circus, R, Puppet, Bosses = require("CircusShow"), require("CircusFx"), require("CircusRules"), require("BossPuppet"), require("Bosses")
	local count = {}
	local function fine(p)
		check(p.X == p.X and p.Magnitude < 120, "огонь труппы далеко от неё")
	end
	table.clear(FX)
	FX = setmetatable({ TEX = {}, DUST = Color3.new(), n = function(n) return n end, isLite = function() return false end, rand = function(a, b) return (a + b) / 2 end,
		after = function(_, f) f() end }, { __index = function(_, k)
		return function(a)
			count[k] = (count[k] or 0) + 1
			local p = typeof(a) == "Vector3" and a or type(a) == "table" and (a.at or a.center or a.p0)
			if typeof(p) == "Vector3" then
				fine(p)
			end
		end
	end })
	local T = Bosses.timing(true, 3)
	check(math.abs(T.length - T.walk[1] - Show.FIGHT) < 1e-6, "показ труппы длиннее музыки")
	check(T.gate[2] - T.walk[1] < 2, "барабанщик проходит сквозь створки")
	local stage, holder, pups = Show.stage(CFrame.new()), Instance.new("Model"), {}
	check(math.abs((stage * Vector3.new(0, 0, 20)).Z - 47) < 1e-6, "рамка не у ворот")
	for _, look in ipairs({ "fakir", "juggler", "drummer" }) do
		local bones = {}
		for name in pairs(Clips.names(look)) do
			bones[name] = { {}, CFrame.identity, CFrame.identity }
		end
		pups[look] = { actor = Clips.actor(look, bones), height = 5, holder = holder, look = look }
	end
	local s = Show.new(stage, holder)
	local shake, seen, was = {}, {}, {}
	for f = 0, math.floor(Show.FIGHT * 60) do
		local t = f / 60
		__NOW = 1000 + t
		for look, st in pairs(pups) do
			st.ground = stage * Show.place(look, t)
			check(not was[look] or (st.ground.Position - was[look]).Magnitude < 0.5 or look == "fakir" and t < 8.6, look .. " скачет на " .. t)
			was[look] = st.ground.Position
			st.play = { Show.clip(look, t) }
			Puppet.step(st, Styles[look], { a = 1, speed = 0, shout = -9, left = 9, now = __NOW, dt = 1 / 60 }, function() end)
			seen[look] = seen[look] or {}
			seen[look][st.shown] = true
		end
		Show.step(s, t, 1 / 60, pups, function(name) shake[name] = true end)
		local eye, look = Show.camera(t)
		check(eye.Y > 1 and (eye - look).Magnitude > 4, "камера в песке на " .. t)
		for name, at in pairs(was) do
			local d = stage * eye - at
			check((d * Vector3.new(1, 0, 1)).Magnitude > 2.2 or name == "fakir" and t < 8.6, string.format("камера внутри: %s на %.2f с", name, t))
		end
		local kit = pups.fakir.kit
		if kit and t > 1 and math.abs(t - Show.EXHALE[1]) > 0.02 and math.abs(t - Show.EXHALE[2]) > 0.02 then
			check((kit.jetLight.Brightness > 0) == (t >= Show.EXHALE[1] and t < Show.EXHALE[2]), "выдох не по музыке: " .. t)
			check(t > Show.BOOM or kit.light.Brightness < 0.05, "факир светит до взрыва")
			check(t < 9 or t > 11.9 or kit.light.Brightness > 1, "факелы не горят: " .. t)
		end
		check(t < 0.4 or (s.spot.Brightness > 0) == (t < Show.BOOM) or t >= Show.BOOM and t < Show.BOOM + 0.4, "прожектор: " .. t)
	end
	check(shake.Rumble and shake.Kick and (count.emit or 0) >= 1 and (count.ribbon or 0) >= 16, "взрыва или вдоха нет")
	check(seen.fakir.FireEater and seen.juggler.BombDrop and seen.drummer.DrumBow and seen.drummer.DrumDuck, "не все клипы выхода")
	check((stage * Show.place("fakir", 17.5)).Z < 32 and (was.juggler.X < -4) and (was.drummer.X > 4), "к имени стоят не там")
	Show.destroy(s)
	print("выход труппы: клипы, камера, взрыв, вдох и выдох на своих местах")

	-- бой: огонь и предметы на костях, гибель гасит, лишнего не остаётся
	for look, style in pairs({ fakir = Styles.fakir, juggler = Styles.juggler, drummer = Styles.drummer }) do
		local arena, model, root = Instance.new("Model"), Instance.new("Model"), Instance.new("Part")
		root.CFrame = CFrame.new(0, 5, 0)
		model.Parent, arena.Parent = arena, workspace
		local st = { model = model, root = root, yaw = 0, height = 5, actor = pups[look].actor }
		local function run(name, from, seconds)
			for i = 1, math.floor(seconds * 60) do
				__NOW += 1 / 60
				st.shown, st.shownAt = name, from + i / 60
				st.actor:play(1, name, from + i / 60, 0.1)
				style.also(st, __NOW, 1 / 60)
				st.actor:step(1 / 60)
			end
		end
		run(style.idle, 0, 0.5)
		for move, m in pairs(style.moves) do
			model:SetAttribute("Move", move)
			model:SetAttribute("WindupLen", m.strike)
			model:SetAttribute("WindupAt", __NOW)
			model:SetAttribute(move == "bomb" and "BombSpot" or "RingSpot", Vector3.new(0, 0.15, -12))
			run(m.clip, 0, m.strike)
			model:SetAttribute("WindupAt", nil)
			model:SetAttribute("StrikeAt", __NOW)
			model:SetAttribute("BurnUntil", __NOW + 1)
			local thing = nil
			if move == "bomb" or move == "hoop" then
				thing = Instance.new("Model")
				thing.Name = move == "bomb" and "CircusBomb" or "CircusHoop"
				for k, v in pairs(move == "bomb" and { From = Vector3.new(1, 4, -2), To = Vector3.new(0, 0, -12), At = __NOW } or { Pos = Vector3.new(0, 0, -2), Course = 0, At = __NOW }) do
					thing:SetAttribute(k, v)
				end
				thing.Parent = arena
			end
			run(m.clip, m.strike, 0.3)
			if look == "fakir" then
				check((st.kit.jetLight.Brightness > 0) == (move == "stream") and (st.kit.ringLight.Brightness > 0) == (move == "ring"), "огонь не тот: " .. move)
			else
				local kept = next(move == "bomb" and st.kit.flying or st.kit.rolling)
				check(kept, "не рисуется: " .. move)
				if move == "bomb" then
					local f = st.kit.flying[kept]
					run(style.idle, 0, 0.3)
					check(f.hint.Enabled, "над бомбой нет подсказки")
					thing:SetAttribute("Home", Vector3.new(0, 1, -12))
					thing:SetAttribute("BackTo", Vector3.new(0, 3, 0))
					thing:SetAttribute("BackAt", __NOW)
					run(style.idle, 0, 0.1)
					check(not f.hint.Enabled, "подсказка висит над отбитой бомбой")
				end
				thing.Parent = nil
				run(style.idle, 0, 0.1)
				check(not next(move == "bomb" and st.kit.flying or st.kit.rolling), "осталась после боя: " .. move)
			end
			run(style.idle, 0, 1)
			if look == "fakir" then
				check(st.kit.jetLight.Brightness == 0 and st.kit.ringLight.Brightness == 0, "огонь не гаснет: " .. move)
			end
		end
		if look == "drummer" then
			table.clear(SOUNDS)
			model:SetAttribute("Drumming", true)
			local name, t = style.choose(st, __NOW)
			check(name == "DrumBeat" and t, "не барабанит")
			run("DrumBeat", 0, 1)
			check((SOUNDS.CircusDrum or 0) >= 3, "барабана не слышно")
		end
		model:SetAttribute("BombedAt", __NOW)
		model:SetAttribute("StunUntil", __NOW + R.BOMB_STUN)
		__NOW += 0.5
		check(style.choose(st, __NOW), look .. ": не оглушён")
		__NOW += R.BOMB_STUN
		model:SetAttribute("Drumming", nil)
		check(not style.choose(st, __NOW), look .. ": оглушён навсегда")
		if look == "fakir" then
			model:SetAttribute("FinaleAt", __NOW)
			check(style.choose(st, __NOW + 0.1) == "FireEater", "последний номер без огня")
			model:SetAttribute("DieAt", __NOW)
			run("FakirDeath", 0, 1.2)
			check(st.kit.light.Brightness < 0.05, "после гибели факелы горят")
		end
		arena:Destroy()
	end
	print("огонь труппы в бою: струя, круг, бомба, обруч, барабан")
end

-- Паладин тьмы: приёмы на своих клипах, лучи и круги только в свой приём, молот у стены не улетает за неё; выход по долям, свет возвращается
do
	local R, Paladin = require("PaladinRules"), require("PaladinFx")
	local count = {}
	local function fine(p)
		check(p.X == p.X and p.Magnitude < 90, "эффект паладина далеко от него: " .. tostring(p))
	end
	local function brush(name, where)
		return function(o)
			fine(where(o))
			count[name] = (count[name] or 0) + 1
		end
	end
	table.clear(FX)
	FX = setmetatable({ n = function(n)
		return n
	end, isLite = function()
		return false
	end, rand = function(a, b)
		return (a + b) / 2
	end, after = function(_, f)
		f()
	end, TEX = { glow = "" }, sparks = fine, light = fine, puffs = brush("puffs", function(o)
		return o.at
	end), ring = brush("ring", function(o)
		return o.center
	end), chunks = brush("chunks", function(o)
		return o.center
	end), arc = brush("arc", function(o)
		return o.cf.Position
	end), blade = brush("blade", function(o)
		return o.a
	end) }, { __index = function(_, k)
		error("нет такой кисти: " .. tostring(k))
	end })
	local store, cardOf = Instance.new("Folder"), Instance.new("Model")
	store.Name, cardOf.Name = "WeaponModels", "Paladin_Light"
	local holy = Instance.new("SurfaceAppearance")
	holy.Name = "Holy"
	holy.Parent, cardOf.Parent, store.Parent = cardOf, store, game:GetService("ReplicatedStorage")
	local function body3d()
		local hd, mesh, own = Instance.new("Model"), Instance.new("MeshPart"), Instance.new("SurfaceAppearance")
		own.Name = "Dark"
		own.Parent, mesh.Parent = mesh, hd
		return hd, mesh
	end

	for _, m in ipairs(game:GetService("CollectionService"):GetTagged("TrialCreep")) do
		m.Parent = nil
	end
	table.clear(BONES)
	local arena, model, torch, flame = Instance.new("Folder"), Instance.new("Model"), Instance.new("Part"), Instance.new("PointLight")
	torch.Name, torch.Color, flame.Color = "Torch", Color3.new(1, 0.5, 0), Color3.new(1, 0.5, 0)
	flame.Parent, torch.Parent, arena.Parent = torch, arena, workspace
	local root, body, joint = Instance.new("Part"), Instance.new("Part"), Instance.new("Motor6D")
	local hd = body3d()
	root.Name, body.Name, hd.Name, joint.Name = "HumanoidRootPart", "Body", "HD", "Body"
	root.CFrame, body.CFrame = CFrame.new(0, 8, 0), CFrame.new(0, 8, 0)
	joint.Parent, body.Parent, root.Parent, hd.Parent, model.Parent = body, model, model, model, arena
	for name in pairs(Clips.names("paladin")) do
		BONES[name] = { {}, CFrame.identity, CFrame.identity }
	end
	local people, fight = game:GetService("Players"), "Arena_1"
	local wasPlayer = people.LocalPlayer
	arena.Name = "Arena_1"
	rawset(people, "LocalPlayer", { GetAttribute = function(_, name)
		return name == "ArenaFight" and fight or nil
	end })
	for k, v in pairs({ Look = "paladin", RootHeight = 8, FloorY = 0, Waking = 1 }) do
		model:SetAttribute(k, v)
	end
	game:GetService("CollectionService"):AddTag(model, "TrialCreep")
	__C.BossLife = nil
	require("BossLife")
	local function run(seconds)
		for _ = 1, math.floor(seconds * 60 + 0.5) do
			__NOW += 1 / 60
			game:GetService("RunService").PreSimulation:__fire(1 / 60)
		end
	end
	local function like(name, t, text)
		for _, bone in ipairs({ "Body", "ArmR", "ForeR", "Head" }) do
			local want, got = Clips.at("paladin", name, bone, t), BONES[bone] and BONES[bone][1].Transform
			check(not want or got and (want.LookVector - got.LookVector).Magnitude < 0.12, text .. ": " .. bone)
		end
	end
	run(0.2)
	check(not hd:FindFirstChild("PaladinWear"), "свет надет, пока модель спрятана")
	model:SetAttribute("Waking", nil)
	run(1)
	local wear = hd:FindFirstChild("PaladinWear")
	check(wear, "свет не надет")
	check(torch.Color.B > 0.9 and flame.Color.B > 0.9, "факелы в бою не лиловые")
	check(DUSK > 0.3 and DUSK < 0.5, "в бою темно не так: " .. DUSK)
	local function beams() -- сколько видимых лучей
		local n = 0
		for _, p in ipairs(wear:GetChildren()) do
			n += p:IsA("Part") and p.Size.Z == R.BEAM_LEN and p.Transparency < 0.8 and 1 or 0
		end
		return n
	end
	local function act(move, t, more)
		for k, v in pairs(more or {}) do
			model:SetAttribute(k, v)
		end
		model:SetAttribute("ActRate", 1)
		model:SetAttribute("ActAt", __NOW)
		model:SetAttribute("Act", move)
		run(t)
		like(R.CLIP[move], t, "приём " .. move)
	end
	local function done(text)
		model:SetAttribute("Act", nil)
		run(1)
		like("Idle", __NOW, "не вернулся в стойку после " .. text)
		check(beams() == 0, "лучи остались после " .. text)
	end
	act("combo", 3)
	check(count.arc == 2, "взмахов нарисовано " .. tostring(count.arc))
	count.chunks = 0
	run(1)
	check(count.chunks == 1, "удара о песок не видно")
	done("серии")
	for _, reach in ipairs({ R.REACH, 20 }) do
		act("throw", 1.5, { ThrowReach = reach })
		local worst, glow = 0, wear:FindFirstChildWhichIsA("PointLight", true).Parent
		for f = 1, 110 do -- молот кружится, фонарь ходит вокруг середины до 8 стадов
			run(1 / 60)
			local want = R.hammer(1.5 + f / 60, reach)
			if want then
				worst = math.max(worst, math.abs(-glow.Position.Z - want), math.abs(glow.Position.X))
			end
		end
		check(worst < 12, string.format("молот нарисован в %.1f стада от удара", worst))
		done("броска")
	end
	act("eclipse", 2.5, { HolySpots = "8.0,-10.0;-9.0,6.0;0.0,14.0" })
	check(DUSK > 0.65, "в затмение светло: " .. DUSK)
	fight = nil -- погиб, товарищи бьются дальше
	run(0.1)
	check(DUSK > 0.2, "после гибели посветлело рывком: " .. DUSK)
	run(1.5)
	check(DUSK == 0, "погибшему всё ещё темно: " .. DUSK)
	fight, DUSK = "Arena_2", 0.33 -- рядом свой бой с другим боссом: его свет не трогаем
	run(0.3)
	check(DUSK == 0.33, "чужой паладин меняет небо: " .. DUSK)
	fight, DUSK = "Arena_1", 0
	model:SetAttribute("Act", nil)
	run(1)
	act("eclipse", 2.5)
	local seen = 0
	for _, p in ipairs(wear:GetChildren()) do
		if p.Size.X == 44 and p.Transparency < 0.85 then
			seen += 1
			local over = false
			for _, c in ipairs({ { 8, -10 }, { -9, 6 }, { 0, 14 } }) do
				over = over or R.inHoly(p.Position.X - c[1], p.Position.Z - c[2])
			end
			check(over, "столб света не над кругом")
		end
	end
	check(seen == 3, "столбов света " .. seen)
	run(3)
	done("затмения")
	for _, way in ipairs({ 1, -1 }) do
		act("rays", 4, { RaysWay = way })
		check(beams() == R.BEAMS * 2, "лучей видно " .. beams())
		for _, p in ipairs(wear:GetChildren()) do -- нарисованный луч там же, где считает сервер
			if p.Size.Z == R.BEAM_LEN then
				local q = p.CFrame * Vector3.new(0, 0, -10)
				check(R.inRays(q.X, q.Z, 4, way), "луч нарисован не там, где бьёт")
			end
		end
		run(4)
		done("лучей")
	end
	act("kneel", 0.8)
	act("pray", 2)
	check((count.blade or 0) > 10, "молитвы не видно")
	act("broken", 0.6)
	act("burst", 1)
	model:SetAttribute("Fury", true)
	done("взрыва")
	model:SetAttribute("DieAt", __NOW)
	run(1.2)
	like("Death", 1.2 * Styles.paladin.dieRate, "гибель")
	check(not POPPED[model], "паладин лопнул раньше времени")
	check(DUSK < 0.1, "после победы темно")
	run(0.2)
	check(POPPED[model], "паладин не лопнул до того, как сервер его убрал")
	model.Parent = nil
	run(0.1)
	check(torch.Color.B < 0.1 and flame.Color.B < 0.1 and DUSK == 0, "факелы не вернули свой цвет")
	rawset(people, "LocalPlayer", wasPlayer)

	-- выход
	local Puppet, Bosses, Acts = require("BossPuppet"), require("Bosses"), require("BossActs")
	local T, act = Bosses.Own[9], Acts.Looks.paladin
	local bones = {}
	for name in pairs(Clips.names("paladin")) do
		bones[name] = { {}, CFrame.identity, CFrame.identity }
	end
	local hd2, mesh2 = body3d()
	local rig, pup = { look = "paladin", scale = 1, height = 8 }, { actor = Clips.actor("paladin", bones), height = 8, hd = hd2 }
	local shout = T.roar[1] + (T.roar[2] - T.roar[1]) * 0.36
	check(math.abs((shout - T.walk[1]) / T.beat - 26) < 0.05, "удар не на 26-й доле: " .. (shout - T.walk[1]) / T.beat)
	local shown, order, last, darkest, falls, slip = nil, {}, nil, 0, 0, 0
	local foot = {}
	for f = 0, math.floor((T.length - T.walk[1]) * 60) do
		local t = T.walk[1] + f / 60
		local b = (t - T.walk[1]) / T.beat
		local a = math.clamp((t - T.walk[1]) / (T.walk[2] - T.walk[1]), 0, 1)
		local away = Bosses.walk(rig, a)
		local at, _, roles = Acts.at(act, t - T.act[1], T.act[2] - T.act[1], true)
		pup.away, pup.ground = away, CFrame.new(0, 0, away)
		Puppet.step(pup, Styles.paladin, { a = a, speed = math.abs(away - (last or away)) * 60, role = roles and roles[1], t = at, shout = t - shout, left = T.length - t, now = t, dt = 1 / 60, beat = b, unit = T.beat }, function()
			falls += 1
		end)
		check(not last or math.abs(away - last) < 0.3, "дёрнулся на доле " .. b)
		last = away
		darkest = math.max(darkest, DUSK)
		if pup.shown ~= shown then
			shown = pup.shown
			table.insert(order, shown)
		end
		check((mesh2:FindFirstChild("Holy") ~= nil) == (b < 12.1), "раскраска не та на доле " .. b)
		check((mesh2:FindFirstChild("Dark") ~= nil) == (b >= 12.1), "треснувшие латы не на месте на доле " .. b)
		local place = Clips.places(pup.actor)
		for name, r in pairs(DATA.paladin.rest) do
			check((place[name] * Vector3.new(r[2], r[3], r[4])).Y > -0.8, name .. " под полом, " .. pup.shown)
		end
	end
	check(table.concat(order, " ") == "WalkHoly Salute Fall WalkDark Verdict Idle", "порядок выхода паладина: " .. table.concat(order, " "))
	check(darkest > 0.85, "затмение светлое: " .. darkest)
	check(select(2, Paladin.torch(5, 0)) == nil and select(2, Paladin.torch(20, 3)) ~= nil, "факелы лиловеют не вовремя")
	Paladin.leave()
	check(DUSK == 0, "после показа паладина темно")
	print(string.format("паладин: выход %s, шагов %d, темнее всего %.2f", table.concat(order, " "), falls, darkest))
	store:Destroy()
end

-- Одна кость не доехала: полторы секунды ждём, потом босс двигается без неё, а доехавшую подхватывает
-- Выход йети: идёт из метели шагом клипа, рыбалка 1:1 со временем показа, лёд от ворот до стен, лунка, шлем на крюке и на льду; в бою тень и рыбина
do
	local Puppet, Bosses, Acts = require("BossPuppet"), require("Bosses"), require("BossActs")
	local style, act, T = Styles.yeti, Acts.Looks.yeti, Bosses.Own[4]
	local old = FX
	local function near(p)
		p = typeof(p) == "CFrame" and p.Position or p
		check(p.X == p.X and p.Magnitude < 90, "брызги далеко")
	end
	local drawn = 0
	FX = setmetatable({ TEX = {}, n = function(n)
		return n
	end, isLite = function()
		return false
	end, rand = function(a, b)
		return (a + b) / 2
	end, after = function(_, f)
		f()
	end, puffs = function(o)
		near(o.at)
	end, chunks = function(o)
		near(o.center)
		drawn += 1
	end, emit = near, arc = function(o)
		near(o.cf)
	end }, { __index = function(_, k)
		error("нет такой кисти: " .. tostring(k))
	end })
	local RS = game:GetService("ReplicatedStorage")
	local store = RS:FindFirstChild("WeaponModels") or Instance.new("Folder")
	store.Name, store.Parent = "WeaponModels", RS
	for _, name in ipairs({ "Yeti_Fish", "Yeti_Helmet" }) do
		local m, p = Instance.new("Model"), Instance.new("Part")
		m.Name, p.Name, p.Size, p.CFrame = name, name, Vector3.new(2, 7, 1), CFrame.new()
		p.Parent, m.Parent = m, store
	end
	local function find(kit, name)
		for _, p in ipairs(kit.folder:GetChildren()) do
			if p.Name == name then
				return p
			end
		end
		return nil
	end
	local bones, order, seen = {}, {}, {}
	for name in pairs(Clips.names("yeti")) do
		bones[name] = { {}, CFrame.identity, CFrame.identity }
	end
	local holder = Instance.new("Model")
	local rig = { look = "yeti", scale = 1, height = 5.6 }
	local pup = { actor = Clips.actor("yeti", bones), height = 5.6, holder = holder, ground = CFrame.new(), away = 0 }
	table.clear(SOUNDS)
	local last, jumps, slid, hung, landed, holes, long = nil, 0, 0, 0, nil, 0, 0
	for f = 0, math.floor((T.length - T.walk[1]) * 60) do
		local t = T.walk[1] + f / 60
		__NOW = t
		local a = math.clamp((t - T.walk[1]) / (T.walk[2] - T.walk[1]), 0, 1)
		local away = Bosses.walk(rig, a)
		local speed = last and (last - away) * 60 or 0
		check(speed > -1e-6, "йети пятится")
		if speed > 7 then
			jumps += 1
		elseif a < 1 and f > 1 then
			slid = math.max(slid, speed)
		end
		last, pup.away, pup.ground = away, away, CFrame.new(0, 0, away)
		local at, _, roles = Acts.at(act, t - T.act[1], T.act[2] - T.act[1], true)
		Puppet.step(pup, style, { a = a, speed = speed, role = roles and roles[1], t = at, shout = -1, left = T.length - t, now = t, dt = 1 / 60 }, function() end)
		if not seen[pup.shown] then
			seen[pup.shown] = true
			table.insert(order, pup.shown)
		end
		local c = t - T.act[1]
		if c > 0.05 and c < 15.7 then
			check(pup.shown == "IceFishing" and math.abs(pup.shownAt - c) < 0.03, string.format("рыбалка сбилась на %.2f с", c))
		end
		local kit = pup.kit
		if kit then
			long = math.max(long, kit.rope.Size.Z)
			check(kit.rope.CFrame.Y > -1.5 and kit.rope.Size.Z < 22, string.format("верёвка улетела на %.2f с: %.1f", c, kit.rope.Size.Z))
			local h = find(kit, "Yeti_Helmet")
			if h and h.CFrame.Y > -100 then
				check(c > 10.3 and h.CFrame.Y > -4, "шлем не вовремя")
				hung = c < 11.86 and hung + 1 or hung
				landed = c > 14 and h.CFrame.Position or landed
			end
			holes = math.max(holes, kit.hole.Size.Y)
		end
	end
	check(jumps <= 1 and math.abs(slid - style.pace) < 0.05 and last == 0, string.format("шаг йети: склеек %d, быстрее всего %.2f, остаток %.1f", jumps, slid, last))
	check(table.concat(order, " ") == "Idle Walk IceFishing" and pup.shown == style.idle, "порядок показа йети: " .. table.concat(order, " "))
	check(hung > 60 and landed and landed.Z > 14 and landed.Z < 19 and landed.Y > 0.8, "шлем не долетел")
	check(math.abs(holes - 2.5) < 0.05 and drawn >= 10, string.format("лунка %.2f, брызг %d", holes, drawn))
	check((SOUNDS.YetiShow or 0) == 1 and (SOUNDS.CrowdCheer or 0) == 1 and #MOODS == 1, "звук выхода не один раз")
	local ice = workspace:FindFirstChild("YetiIce")
	check(ice, "льда нет")
	local disc
	for _, p in ipairs(ice:GetChildren()) do
		disc = disc or p.Material == Enum.Material.Ice and p
	end
	check(math.abs(disc.Size.Y - 96) < 0.1 and (disc.CFrame.Position * Vector3.new(1, 0, 1) - Vector3.new(0, 0, -11)).Magnitude < 1.5, "лёд не на арене")
	print(string.format("показ йети: %s, верёвка до %.1f", table.concat(order, " "), long))

	-- бой: свой клип на каждый приём, тень ползёт к кругу, рыбина выпрыгивает и прячется
	local folder, root = Instance.new("Model"), Instance.new("Part")
	folder.Parent = workspace
	root.CFrame = CFrame.new(0, 5.6, 0)
	local st = { model = folder, root = root, yaw = 0, height = 5.6, actor = Clips.actor("yeti", bones) }
	local shade, top, under = 0, -99, 0
	local function run(name, from, seconds)
		for i = 1, seconds * 60 do
			__NOW += 1 / 60
			st.actor:play(1, name, from + i / 60, 0.1)
			st.actor:step(1 / 60)
			style.after(st, __NOW, 1 / 60)
			for n, p in ipairs(st.kit and st.kit.folder:GetChildren() or {}) do
				if p.Name == "Yeti_Fish" and p.CFrame.Y > -100 then
					if p.Material == Enum.Material.SmoothPlastic and p.Size.Z < 0.1 then
						shade += 1
					else
						top = math.max(top, p.CFrame.Y)
						under += 1
					end
				end
			end
		end
	end
	run("Idle", 0, 1)
	folder:SetAttribute("BiteSpot", Vector3.new(6, 0.15, -18))
	for move, m in pairs(style.moves) do
		drawn = 0
		folder:SetAttribute("Move", move)
		folder:SetAttribute("WindupLen", m.strike)
		folder:SetAttribute("WindupAt", __NOW)
		run(m.clip, 0, m.strike)
		folder:SetAttribute("WindupAt", nil)
		folder:SetAttribute("StrikeAt", __NOW)
		folder:SetAttribute(move == "slap" and "SlapAt" or "None", __NOW)
		run(m.clip, m.strike, 1)
		check(move == "slap" or drawn > 0, "лёд не летит: " .. move)
	end
	run("Idle", 0, 2)
	check(shade > 100 and top > 6 and top < 12, string.format("рыбина: тень %d, высота %.1f", shade, top))
	check(st.kit.fish[1][1].CFrame.Y < -100 and st.kit.pool.CFrame.Y < -100, "рыбина осталась на льду")
	check(SOUNDS.YetiBite == 1 and SOUNDS.YetiBreak == 1, "звук рыбины или бура")
	folder.Parent = nil
	FX = old
	print(string.format("бой йети: рыбина выпрыгивает на %.1f", top))
end

-- Одна кость не доехала: полторы секунды ждём, потом босс двигается без неё, а доехавшую подхватывает
for _, look in ipairs({ "gravedigger", "robot", "minotaur", "city", "fakir", "juggler", "drummer", "yeti" }) do
	local CS = game:GetService("CollectionService")
	for _, m in ipairs(CS:GetTagged("TrialCreep")) do
		m.Parent = nil
	end
	table.clear(BONES)
	local names, lost = Clips.names(look), nil
	local move, m = next(Styles[look].moves)
	for name in pairs(names) do -- теряем кость, которую видно в ударе
		local cf = Clips.at(look, m.clip, name, m.strike)
		if not lost and cf and cf.LookVector.Z > -0.98 then
			lost = name
		end
		BONES[name] = { {}, CFrame.identity, CFrame.identity }
	end
	check(lost, look .. ": нет подвижной кости")
	local late = BONES[lost]
	BONES[lost] = nil
	local model = Instance.new("Model")
	local root, body, hd, joint, mesh = Instance.new("Part"), Instance.new("Part"), Instance.new("Model"), Instance.new("Motor6D"), Instance.new("Part")
	root.Name, body.Name, hd.Name, joint.Name, mesh.Name = "HumanoidRootPart", "Body", "HD", "Body", "Mesh"
	root.CFrame, body.CFrame, mesh.CFrame = CFrame.new(0, 8, 0), CFrame.new(0, 8, 0), CFrame.new(0, 8, 0)
	joint.Parent, mesh.Parent, body.Parent, root.Parent, hd.Parent, model.Parent = body, hd, model, model, model, workspace
	model:SetAttribute("Look", look)
	model:SetAttribute("RootHeight", 8)
	model:SetAttribute("FloorY", 0)
	CS:AddTag(model, "TrialCreep")
	__C.BossLife = nil
	require("BossLife")
	local function run(seconds)
		for _ = 1, math.floor(seconds * 60 + 0.5) do
			__NOW += 1 / 60
			game:GetService("RunService").PreSimulation:__fire(1 / 60)
		end
	end
	local function moving()
		for _, b in pairs(BONES) do
			if b[1].Transform then
				return true
			end
		end
		return false
	end
	run(1.3)
	check(not moving(), look .. ": не подождал кость")
	run(0.4)
	check(moving(), look .. ": без одной кости стоит столбом")
	BONES[lost] = late
	run(0.4)
	model:SetAttribute("Move", move)
	model:SetAttribute("WindupLen", m.strike)
	model:SetAttribute("WindupAt", __NOW)
	run(m.strike)
	local want, got = Clips.at(look, m.clip, lost, m.strike), late[1].Transform
	check(got and (want.LookVector - got.LookVector).Magnitude < 0.12, look .. ": доехавшую кость не подхватил: " .. lost)
	model.Parent = nil
end
print("кость опоздала: боссы ждут 1,5 с и дерутся без неё")

print("клипы боссов: всё верно")
