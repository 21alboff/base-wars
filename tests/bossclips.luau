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
