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
	fx.gather(c)
	fx.slam(c)
	fx.howl(c)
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
