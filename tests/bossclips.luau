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
