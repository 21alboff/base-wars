--!nocheck
-- Проигрывает постановки SkillShow и движения SkillPoses по времени и печатает кадры (см. skillshow.mjs).
-- skillshow.mjs ставит перед этим файлом shim.luau, модули StrikeFx, SkillShow, SkillPoses (Fx, Show, P) и функцию
-- кадра тела из skillposes.luau (bodyFrame). Часы и твины здесь свои: CLOCK.
local FPS = SHOW_FPS or 20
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

-- Частицы: у заглушки Roblox их нет, считаем полёт сами (скорость, торможение, падение)
local bits = {}
local bitRng = Random.new(7)
local function keyed(seq, k)
	if type(seq) == "number" then
		return seq
	end
	for i = 2, #seq do
		local a, b = seq[i - 1], seq[i]
		if k <= b[1] then
			return a[2] + (b[2] - a[2]) * (k - a[1]) / math.max(1e-6, b[1] - a[1])
		end
	end
	return seq[#seq][2]
end
getmetatable(workspace).Emit = function(self, count)
	for _ = 1, count do
		local v = V3(bitRng:NextNumber(-1, 1), bitRng:NextNumber(-1, 1), bitRng:NextNumber(-1, 1))
		table.insert(bits, { e = self, at = CLOCK, p = self.Parent.WorldPosition or self.Parent.WorldCFrame and self.Parent.WorldCFrame.Position or self.Parent.Position or V3(0, 0, 0), v = (v.Magnitude > 0.01 and v.Unit or V3(0, 1, 0)) * bitRng:NextNumber(self.Speed[1], self.Speed[2]),
			life = bitRng:NextNumber(self.Lifetime[1], self.Lifetime[2]), rot = bitRng:NextNumber(0, 360), spin = self.RotSpeed and bitRng:NextNumber(self.RotSpeed[1], self.RotSpeed[2]) or 0, last = CLOCK })
	end
end
local function dumpBits()
	for i = #bits, 1, -1 do
		local b = bits[i]
		local k = (CLOCK - b.at) / b.life
		if k >= 1 then
			table.remove(bits, i)
		else
			local dt = CLOCK - b.last
			b.last = CLOCK
			b.v = b.v * math.exp(-(b.e.Drag or 0) * 0.7 * dt) + (b.e.Acceleration or V3(0, 0, 0)) * dt
			b.p += b.v * dt
			local name = "spark"
			for key, id in pairs(Fx.TEX) do
				if id == b.e.Texture then
					name = key
				end
			end
			if name ~= "spark" or not string.find(b.e.Texture, "smoke") then
				local c = b.e.Color
				print("L " .. table.concat({ name, vec(b.p), n3(keyed(b.e.Size, k)), rgb(c), n3(b.rot + b.spin * k * b.life), n3(b.e.Squash and keyed(b.e.Squash, k) or 0) }, " "))
			end
		end
	end
end

local peak, peakParts = 0, 0
TIP = V3(0, 4, -3) -- навершие посоха: берём из печати тела
local rawPrint = print
function print(line, ...)
	local x, y, z = string.match(tostring(line), "^O (%S+) (%S+) (%S+)")
	if x then
		TIP = V3(tonumber(x), tonumber(y), tonumber(z))
	end
	rawPrint(line, ...)
end
EXTRA = {} -- строки кадра от самого ролика (болван)
local function dump()
	dumpBits()
	for _, b in ipairs(workspace:FindFirstChild("StrikeFx"):GetChildren()) do
		if b.ClassName == "Beam" and b.Enabled and b.FaceCamera == false then
			local a0, a1 = b.Attachment0.WorldCFrame, b.Attachment1.WorldCFrame
			local name
			for key, id in pairs(Fx.TEX) do
				name = id == b.Texture and key or name
			end
			local mid = (a0.Position + a1.Position) / 2
			print("Q " .. table.concat({ name, vec(mid), vec(a0.RightVector), vec(a0.UpVector), n3(b.Width0), rgb(b.Color), n3(b.Transparency), n3(b.LightEmission) }, " "))
		elseif b.ClassName == "Beam" and b.Enabled then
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
		local pose, blade, at = body(t, f)
		bodyFrame("x", pose, blade, class, at)
		for _, q in ipairs(queue) do
			if not q.done and t >= q[1] then
				q.done = true
				q[2]()
			end
		end
		Fx.step(CLOCK)
		for i, line in ipairs(EXTRA) do
			print(line)
			EXTRA[i] = nil
		end
		dump()
	end
	table.clear(bits)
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
ability("necro", "W", "C", 1.8, { center = G(0, 0), r = 30, dur = 1.8 })

-- Новый уровень героя (LevelShow): нарастание и взрыв
clip("mage.levelup", "mage", 2, { { 0.3, function()
	LevelShow.charge(G(0, 0), 0.45)
end }, { 0.75, function()
	LevelShow.burst(G(0, 0))
end } }, function()
	return {}, 0
end)
-- Опасные зоны (ZoneShow): замах 1 с, удар, рассыпание. Герой стоит рядом, на месте существа — брусок.
do
	local function flat(p)
		return V3(p.X, 0, p.Z)
	end
	local DISC = CFrame.Angles(0, 0, math.rad(90))
	local LANE = CFrame.lookAt(V3(0, 0, -4), V3(0, 0, -5))
	local function zone(name, info, hit, length, at, more)
		info.ground = flat
		local on = true
		local plays = { { 0, function()
			if hit then
				Zone.warn(info, function()
					return on
				end)
			end
		end }, { 1, function()
			on = false
			if hit then
				Zone.strike(hit, info, 0.45)
			end
		end } }
		for _, q in ipairs(more or {}) do
			table.insert(plays, q)
		end
		clip("zone." .. name, "rogue", length, plays, function(t)
			if at then
				local p = type(at) == "function" and at(t) or at
				table.insert(EXTRA, "P " .. table.concat({ "Block", "Slate", vec(p + V3(0, 3, 0)), "1,0,0", "0,1,0", "3,6,3", "96,88,92", "0" }, " "))
			end
			return {}, 90, V3(5, 0, 6)
		end)
	end
	local function circle(r, x, z)
		return { kind = "circle", center = V3(x or 0, 0.15, z or -4), radius = r, cf = CFrame.new(x or 0, 0.15, z or -4) * DISC }
	end
	zone("slam", circle(9), "slam", 2.6, V3(0, 0, -4))
	zone("throw", circle(4.5), "slam", 2.6, V3(0, 0, -18))
	zone("roar", circle(14), "roar", 2.8, V3(0, 0, -4))
	zone("sweep", { kind = "sweep", center = V3(0, 0.15, -4), cf = CFrame.lookAt(V3(0, 0.15, -4), V3(0, 0.15, 5)), size = V3(20, 0.2, 11.5) }, "sweep", 2.2, V3(0, 0, -9))
	zone("charge", { kind = "charge", center = V3(0, 0.15, -4), cf = CFrame.lookAt(V3(0, 0.15, -4), V3(20, 0.15, -4)), size = V3(6, 0.2, 28) }, "charge", 2.6, function(t)
		return V3(-14 + 25 * math.clamp((t - 1) / 0.45, 0, 1), 0, -4)
	end)
	local done = {}
	local live = true
	local function alive()
		return live
	end
	zone("collapse", circle(20), "slam", 3, V3(0, 0, -4), { { 0, function()
		live = true
		for i, s in ipairs({ circle(3.5, 7, -2), circle(3.5, -9, -9) }) do
			s.ground = flat
			done[i] = Zone.safe(s, alive, 6)
		end
	end }, { 1.02, function()
		live = false
		done[1]()
		done[2]()
	end } })
	local pool = circle(4.5)
	pool.ground, pool.puddle = flat, true
	zone("puddle", pool, nil, 3.4, nil, { { 0, function()
		live = true
		Zone.puddle(pool, alive, 0.25, 8)
	end }, { 2.4, function()
		live = false
		Zone.puddleEnd(pool)
	end } })
end

-- Заряд посоха мага перед выстрелом
local function charge(power)
	Show.staffCharge({ power = power, time = 0.12, tip = function()
		return power == 3 and V3(0, 4, -3.8) or TIP
	end, look = function()
		return V3(0, 0, -1)
	end })
end

-- Серия: одиночный удар, пауза, затем три подряд. Позы сливаются так же, как в SkillAction.
for _, class in ipairs({ "mage", "rogue", "necro" }) do
	local beats = { { 0, 1 }, { 1.0, 1 }, { 1.45, 2 }, { 1.9, 3 } }
	local plays = {}
	for _, b in ipairs(beats) do
		table.insert(plays, { b[1] + 0.09, function()
			Show.strike(class, b[2], HERO)
		end })
		if class == "mage" then
			table.insert(plays, { b[1], function()
				charge(b[2])
			end })
			table.insert(plays, { b[1] + 0.12, function()
				Show.staffShot(TIP, V3(0, 3, -18), b[2])
				Show.staffFork(TIP, V3(0, 3, -18), V3(5, 3, -20))
				if b[2] == 3 then
					Show.staffFork(TIP, V3(0, 3, -18), V3(-7, 3, -21))
				end
			end })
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
			table.insert(plays, { at, function()
				charge(i)
			end })
			table.insert(plays, { at + 0.12, function()
				Show.staffShot(TIP, home.Position, i)
			end })
		end
		table.insert(plays, { at + 0.12 + FLY, function()
			Punch.hit(foe, home.Position, { dir = V3(0, 0, -1), power = power, colors = mage and { Show.PAL.mage.core, Show.PAL.mage.accent } or nil })
			if mage then
				Show.staffEmber(foe, { power = power, r = 3.1, follow = function()
					return home.Position
				end, dead = function()
					return dead
				end })
			end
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
