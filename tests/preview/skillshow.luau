--!nocheck
-- Проигрывает постановки SkillShow и движения SkillPoses по времени и печатает кадры (см. skillshow.mjs).
-- skillshow.mjs ставит перед этим файлом shim.luau, модули StrikeFx, SkillShow, SkillPoses (Fx, Show, P) и функцию
-- кадра тела из skillposes.luau (bodyFrame). Часы и твины здесь свои: CLOCK.
local FPS = 20
local V3 = Vector3.new
local function n3(x)
	return string.format("%.2f", x)
end
local function vec(v)
	return n3(v.X) .. "," .. n3(v.Y) .. "," .. n3(v.Z)
end
local function rgb(c)
	return string.format("%d,%d,%d", c.R * 255, c.G * 255, c.B * 255)
end
Fx.setGround(function()
	return 0
end)

local peak, peakParts = 0, 0
EXTRA = {} -- строки кадра от самого ролика (болван)
local function dump()
	for _, b in ipairs(workspace:FindFirstChild("StrikeFx"):GetChildren()) do
		if b.ClassName == "Beam" and b.Enabled then
			local a0, a1 = b.Attachment0.WorldCFrame, b.Attachment1.WorldCFrame
			local p0, p3 = a0.Position, a1.Position
			print("B " .. table.concat({ vec(p0), vec(p0 + a0.RightVector * b.CurveSize0), vec(p3 - a1.RightVector * b.CurveSize1), vec(p3),
				n3(b.Width0), n3(b.Width1), rgb(b.Color), n3(b.Transparency), n3(b.LightEmission) }, " "))
		elseif b.ClassName == "Part" then
			local c = b.CFrame
			print("P " .. table.concat({ b.Shape.Name, b.Material.Name, vec(c.Position), vec(c.RightVector), vec(c.UpVector), vec(b.Size), rgb(b.Color), n3(b.Transparency) }, " "))
		end
	end
	local beams, parts = Fx.count()
	peak, peakParts = math.max(peak, beams), math.max(peakParts, parts)
end

-- play(t) зовётся в начале, body(t) -> поза, наклон, сдвиг тела
local function clip(name, class, length, play, body)
	peak, peakParts = 0, 0
	print("CLIP " .. name)
	local base = CLOCK
	local queue = play or {}
	for f = 0, math.floor(length * FPS) do
		local t = f / FPS
		CLOCK = base + t
		for _, q in ipairs(queue) do
			if not q.done and t >= q[1] then
				q.done = true
				q[2]()
			end
		end
		Fx.step(CLOCK)
		local pose, blade, at = body(t, f)
		bodyFrame("x", pose, blade, class, at)
		for i, line in ipairs(EXTRA) do
			print(line)
			EXTRA[i] = nil
		end
		dump()
	end
	CLOCK = base + 100
	Fx.step(CLOCK)
	local beams, parts, left = Fx.count()
	assert(beams == 0 and parts == 0 and left == 0, "эффект не убрал за собой: " .. name .. " " .. beams .. " " .. parts .. " " .. left)
	print(string.format("PEAK %d %d", peak, peakParts))
end

local HERO = CFrame.new(0, 3, 0)
local FOE = V3(0, 3, -11)
local function ability(class, slot, v, length, c, second)
	local skill = P.get(class, slot, v)
	local tag = class .. "." .. slot .. "." .. v
	c.cf = c.cf or HERO
	c.follow = c.follow or function()
		return HERO.Position
	end
	local from, to = c.bodyFrom or V3(0, 0, 0), c.bodyTo or V3(0, 0, 0)
	local plays = { { 0, function()
		if second then
			Show.play(tag .. ".self", c)
		end
		Show.play(tag, c)
	end } }
	for _, q in ipairs(c.more or {}) do
		table.insert(plays, q)
	end
	clip(tag, class, length, plays, function(t)
		if t >= P.length(skill) then
			return {}, class == "mage" and 0 or 90, to
		end
		local pose, blade = P.sample(skill, t)
		local k = skill.travel and math.min(1, t / skill.travel) or 1
		return pose, blade, from:Lerp(to, k) + V3(0, skill.travel and skill.arc * 4 * k * (1 - k) or 0, 0)
	end)
end

local G = function(x, z)
	return V3(x, 0, z)
end
ability("mage", "Q", "A", 1.3, { from = V3(0, 3, 6), center = G(0, -8), r = 6, bodyFrom = V3(0, 0, 6), bodyTo = V3(0, 0, -8) })
ability("mage", "Q", "B", 1.6, { dur = 1.5, r = 6 })
ability("mage", "W", "A", 1.8, { from = V3(0, 3, 0), center = G(0, -15), r = 10 })
ability("mage", "W", "B", 1.1, { from = V3(0, 3, 0), to = V3(0, 3, -30) })
ability("mage", "W", "C", 2.2, { dur = 2.1, r = 25, more = { { 1, function()
	Show.play("mage.W.C.shot", { from = V3(0, 6, 0), to = FOE })
end }, { 1.4, function()
	Show.play("mage.W.C.shot", { from = V3(0, 6, 0), to = FOE + V3(6, 0, 2) })
end } } })
ability("rogue", "Q", "A", 1.2, { from = V3(0, 3, 6), to = V3(0, 3, -10), bodyFrom = V3(0, 0, 6), bodyTo = V3(0, 0, -10) })
ability("rogue", "Q", "B", 1.9, { center = G(0, 0), r = 8, dur = 1.8 })
ability("rogue", "W", "A", 1.2, {})
ability("rogue", "W", "B", 1.1, { r = 8 })
ability("rogue", "W", "C", 1.6, { dur = 1.5, follow = function()
	return FOE
end })
ability("necro", "Q", "A", 1.4, { from = G(-6, -6), to = G(6, -6) })
ability("necro", "Q", "B", 1.4, { center = G(0, 0), r = 8 })
ability("necro", "W", "A", 1.2, { center = G(3, -2), more = { { 0, function()
	Show.play("necro.W.A", { center = G(-3, -2) })
end } } }, true)
ability("necro", "W", "B", 1.4, { from = HERO.Position, to = FOE, more = { { 0.5, function()
	Show.play("necro.W.B", { from = HERO.Position, to = FOE })
end } } }, true)
ability("necro", "W", "C", 1.8, { center = G(0, 0), r = 30 })

-- Новый уровень героя (LevelShow): нарастание и взрыв
clip("mage.levelup", "mage", 2, { { 0.3, function()
	LevelShow.charge(G(0, 0), 0.45)
end }, { 0.75, function()
	LevelShow.burst(G(0, 0))
end } }, function()
	return {}, 0
end)

-- Серия: одиночный удар, пауза, затем три подряд и сильный. Позы сливаются так же, как в SkillAction.
for _, class in ipairs({ "mage", "rogue", "necro" }) do
	local beats = { { 0, 1 }, { 1.0, 1 }, { 1.45, 2 }, { 1.9, 3 }, { 3.0, "charge" }, { 3.65, "heavy" } }
	local plays = {}
	for _, b in ipairs(beats) do
		if b[2] ~= "charge" then
			table.insert(plays, { b[1] + 0.09, function()
				Show.strike(class, b[2], HERO)
			end })
			if class == "mage" then
				table.insert(plays, { b[1] + 0.12, function()
					Show.staffShot(V3(0, 4, -3), V3(0, 3, -18), b[2])
				end })
			end
		end
	end
	local now, prev, last = nil, nil, nil
	clip("combo." .. class, class, 4.7, plays, function(t)
		for i = #beats, 1, -1 do
			if t >= beats[i][1] then
				if now ~= i then
					prev = now and t - beats[now][1] < P.length(P.strikeOf(class, beats[now][2])) and last or nil
					now = i
				end
				local s, at = P.strikeOf(class, beats[i][2]), t - beats[i][1]
				if at >= P.length(s) then
					return {}, class == "mage" and 0 or 90
				end
				local pose, blade = P.sample(s, at)
				pose.blade = blade
				if prev and at < 0.07 then
					pose = P.mix(prev, pose, at / 0.07)
				end
				last = pose
				return pose, pose.blade
			end
		end
	end)
end

-- Попадание по врагу (HitPunch) на болване-бруске: серия из трёх ударов, на третьем он лопается. Маг бьёт издалека.
-- Замирание бьющего и отдача повторяют SkillAction (события Freeze).
for _, class in ipairs({ "rogue", "necro", "mage" }) do
	local mage = class == "mage"
	local foe = Instance.new("Model")
	foe.Parent = workspace
	local block = Instance.new("Part")
	block.Size = V3(2.4, 5, 2.4)
	block.Color = Color3.fromRGB(120, 90, 210)
	block.CFrame = CFrame.new(0, 2.5, mage and -14 or -6)
	block.Parent = foe
	local home, dead = block.CFrame, false
	local beats, plays, hitAt = { 0.2, 1.1, 2 }, {}, nil
	local FLY = mage and 0.12 or 0
	for i, at in ipairs(beats) do
		local power = i == 3 and 1.5 or 1
		table.insert(plays, { at + 0.09, function()
			Show.strike(class, i, HERO)
		end })
		if mage then
			table.insert(plays, { at + 0.12, function()
				Show.staffShot(V3(0, 4, -3), home.Position, i)
			end })
		end
		table.insert(plays, { at + 0.12 + FLY, function()
			Punch.hit(foe, home.Position, { dir = V3(0, 0, -1), power = power, colors = mage and { Show.PAL.mage.core, Show.PAL.mage.accent } or nil })
		end })
		if not mage then
			table.insert(plays, { at + 0.18, function()
				hitAt = { at, 0.05 + 0.05 * power, 0.2 + 0.35 * power }
				Fx.freeze(hitAt[2])
			end })
		end
	end
	table.insert(plays, { 2.22 + FLY, function()
		dead = true
		Punch.pop(foe, home.Position, 2.5, { block.Color, block.Color:Lerp(Color3.new(1, 1, 1), 0.3) })
	end })
	clip("punch." .. class, class, 3.4, plays, function(t, f)
		if not dead then
			local bend = Punch.bend(foe, home, 2.5, CLOCK)
			local cf = bend and home * bend or home
			local white = false
			for _, b in ipairs(beats) do
				local since = t - b - 0.12 - FLY
				white = white or since >= 0 and since < 0.2
			end
			table.insert(EXTRA, "P " .. table.concat({ "Block", white and "Neon" or "SmoothPlastic", vec(cf.Position), vec(cf.RightVector), vec(cf.UpVector), vec(block.Size),
				rgb(white and Color3.new(1, 1, 1) or block.Color), "0" }, " "))
		end
		for i = 3, 1, -1 do
			if t >= beats[i] then
				local s, at, back = P.strikeOf(class, i), t - beats[i], 0
				if hitAt and hitAt[1] == beats[i] and at > 0.18 then
					local k = (at - 0.18 - hitAt[2]) / 0.26
					back = k > 0 and k < 1 and hitAt[3] * math.sin(math.sqrt(k) * math.pi) or 0
					at = math.max(0.18, at - hitAt[2])
				end
				if at >= P.length(s) then
					break
				end
				local pose, blade = P.sample(s, at)
				return pose, blade, V3(0, 0, back)
			end
		end
		return {}, mage and 0 or 90
	end)
end
