--!nocheck
-- Ролик атак без Studio: настоящие StrikeFx, SkillShow, ZoneShow, CreepShow, CreepLife, SkillPoses и существо из
-- Heroes/Creeps на заглушке Roblox. Собирает и запускает tests/preview/attackfilm.py, рисует attackfilm.mjs.
-- Печатает по кадру: B лента, P деталь, M сетка, Q картинка, L частица, C существо (рамка тела и кости), H тело героя.
local Shapes, HDModels, Config = require("CreepShapes"), require("HDModels"), require("Config")
local Fx, Show, Zone, P, Punch = require("StrikeFx"), require("SkillShow"), require("ZoneShow"), require("SkillPoses"), require("HitPunch")
local FPS = 30
local giantView = (LOOK == "Creep_ForestGolem" or LOOK == "Creep_Troll") and 4.4 or nil
local V3 = Vector3.new
local KIND = ({ Creep_Wolf = "Wolf", Creep_WolfLeader = "WolfLeader", Creep_Boar = "Boar", Creep_ForestGolem = "Golem", Creep_Troll = "Troll" })[LOOK]
local spec = Config.Creeps[KIND]
spec.scale = require("TrialRules").Monsters[KIND].scale -- рост как на Арене
Fx.setGround(function()
	return 0
end)
local function flatGround(p)
	return V3(p.X, 0, p.Z)
end

-- сетки камней, как их раздаёт WeaponModels.server.lua
do
	local models = Instance.new("Folder")
	models.Name, models.Parent = "WeaponModels", game:GetService("ReplicatedStorage")
	for name, sh in pairs(require("FxShapes")) do
		local m, p = Instance.new("Model"), Instance.new("MeshPart")
		m.Name, m.Parent = name, models
		p.Size = V3(sh.size[1], sh.size[2], sh.size[3])
		p.CFrame = CFrame.new()
		p.Parent = m
	end
end

-- существо с надетой моделью
local store, tpl = Instance.new("Folder"), Instance.new("Model")
store.Name, store.Parent = "HDModels", game:GetService("ServerStorage")
tpl.Name = LOOK
local sh = Shapes[LOOK]
local mesh = Instance.new("MeshPart")
mesh.Name, mesh.Size = "Creep", V3(sh.size[1], sh.size[2], sh.size[3])
mesh.Parent = tpl
tpl.Parent = store
Config.Creeps.packs = { wolves = { { KIND, 0, 0 } } }
Config.Creeps.camps = { { kind = "wolves", level = 1, x = 150, z = -65 } }
local Creeps = require("Creeps")
Creeps.init({})
Creeps.spawnTrainingCamps()
local model
for _, m in ipairs(workspace:FindFirstChild("Creeps"):GetChildren()) do
	model = model or m:GetAttribute("Creep") and m or nil
end
local body, root, s = model:FindFirstChild("Body"), model.HumanoidRootPart, spec.scale
local joints, pivot = {}, {}
for _, d in ipairs(model:GetDescendants()) do
	if d.ClassName == "Motor6D" then
		joints[d.Name] = d
		if d.Name ~= "Body" then
			pivot[d.Name] = d.Part0.CFrame * d.C0
		end
	end
end
local B0, ROOT0 = body.CFrame, root.CFrame
local stand = model:FindFirstChildOfClass("Humanoid").HipHeight + root.Size.Y / 2
rawset(workspace, "Raycast", function(_, from, dir)
	if from.Y >= 0 and from.Y + dir.Y <= 0 then
		return { Position = V3(from.X, 0, from.Z) }
	end
	return nil
end)
local function camera(pos, at)
	workspace.CurrentCamera = { CFrame = CFrame.lookAt(pos, at), FieldOfView = 60, ViewportSize = Vector2.new(1280, 720) }
end
-- откуда смотрит камера: от неё зависит, какой стороной ляжет серп
local VIEW = {
	["hero.rogue"] = { V3(8.5, 6.2, 8), V3(0, 2.2, -3.6) },
	["hero.necro"] = { V3(10, 7, 8.5), V3(0, 2.2, -4) },
	["hero.mage"] = { V3(11, 8, 7), V3(0, 2.2, -6.5) },
	["beast.Wolf"] = { V3(9.5, 3.8, -3), V3(0, 1.9, -3.6) },
	["beast.WolfLeader"] = { V3(11.5, 4.6, -3), V3(0, 2.4, -4) },
	["beast.Boar"] = { V3(18.5, 6, 2), V3(0, 1.4, -1.8) },
	["beast.Boar.dig"] = { V3(8, 2.6, -11.8), V3(0, 1.6, -13) },
	["beast.Golem.slam"] = { V3(15, 9.5, 8), V3(0, 3.6, -6.5) },
	["beast.Golem.throw"] = { V3(17, 9, 5), V3(0, 4, -7.5) },
	["beast.Troll.club"] = { V3(-13, 7, 5), V3(0.5, 3.2, -4) },
	["beast.Troll.sweep"] = { V3(13, 10, 10), V3(0, 2, -4.5) },
	["beast.Troll.roar"] = { V3(15, 11, 9), V3(0, 2.4, -6.5) },
}
camera(V3(14, 9, 12), V3(0, 2, -4))

------------------------------------------------------------------
-- Печать кадра
------------------------------------------------------------------
local function n3(x)
	return string.format("%.3f", x)
end
local function vec(v)
	return n3(v.X) .. "," .. n3(v.Y) .. "," .. n3(v.Z)
end
local function rgb(c)
	return string.format("%d,%d,%d", c.R * 255, c.G * 255, c.B * 255)
end
local function frameOf(cf)
	return vec(cf.Position) .. " " .. vec(cf.RightVector) .. " " .. vec(cf.UpVector)
end
local BLAZE = require("BlazeTex")
local function texOf(id)
	for key, v in pairs(Fx.TEX) do
		if v == id then
			return key
		end
	end
	for key, v in pairs(BLAZE) do
		if v == id then
			return "@" .. key
		end
	end
	return "-"
end

local bits, bitRng = {}, Random.new(7)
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
		local a = self.Parent
		if a and a.WorldCFrame and self.SpreadAngle and self.SpreadAngle.X < 180 then -- конус вдоль оси Y точки вылета
			local sx, sy = math.rad(self.SpreadAngle.X), math.rad(self.SpreadAngle.Y)
			v = a.WorldCFrame:VectorToWorldSpace(CFrame.Angles(bitRng:NextNumber(-sx, sx), 0, bitRng:NextNumber(-sy, sy)) * V3(0, 1, 0))
		end
		if a and self.Speed then
			table.insert(bits, { e = self, at = __NOW, p = a.WorldCFrame and a.WorldCFrame.Position or a.WorldPosition or a.Position or V3(0, 0, 0), v = (v.Magnitude > 0.01 and v.Unit or V3(0, 1, 0)) * bitRng:NextNumber(self.Speed[1], self.Speed[2]),
				life = bitRng:NextNumber(self.Lifetime[1], self.Lifetime[2]), start = self.FlipbookStartRandom and bitRng:NextInteger(0, 63) or 0, rot = self.Rotation and bitRng:NextNumber(self.Rotation[1], self.Rotation[2]) or 0, spin = self.RotSpeed and bitRng:NextNumber(self.RotSpeed[1], self.RotSpeed[2]) or 0, last = __NOW })
		end
	end
end
local function dumpBits()
	for i = #bits, 1, -1 do
		local b = bits[i]
		local k = (__NOW - b.at) / b.life
		if k >= 1 then
			table.remove(bits, i)
		else
			local dt = __NOW - b.last
			b.last = __NOW
			b.v = b.v * math.exp(-(b.e.Drag or 0) * 0.7 * dt) + (b.e.Acceleration or V3(0, 0, 0)) * dt
			b.p += b.v * dt
			local tex = texOf(b.e.Texture)
			if tex == "-" and string.find(b.e.Texture, "sparkles") then
				tex = "spark"
			end
			if string.sub(tex, 1, 1) == "@" then
				local e, t = b.e, __NOW - b.at
				local mode = e.FlipbookMode and e.FlipbookMode.Name
				local frame = mode == "OneShot" and math.floor(k * 63.9) or mode and (b.start + math.floor(t * e.FlipbookFramerate[1])) % 64 or -1
				local way = e.Orientation and e.Orientation.Name
				local c = type(e.Color) == "table" and e.Color[1] and e.Color[1]:Lerp(e.Color[2], k) or e.Color or Color3.new(1, 1, 1)
				print("F " .. table.concat({ string.sub(tex, 2), vec(b.p), n3(keyed(e.Size, k)), rgb(c), n3(b.rot + b.spin * t), n3(e.Squash and keyed(e.Squash, k) or 0), n3(e.Transparency and keyed(e.Transparency, k) or 0), n3(e.LightEmission or 0),
					n3(e.Brightness or 1), frame, way == "VelocityParallel" and 2 or way == "FacingCameraWorldUp" and 1 or 0, vec(b.v), n3(e.ZOffset or 0) }, " "))
			elseif tex ~= "-" then
				print("L " .. table.concat({ tex, vec(b.p), n3(keyed(b.e.Size, k)), rgb(b.e.Color[1] or b.e.Color), n3(b.rot + b.spin * k * b.life), n3(b.e.Squash and keyed(b.e.Squash, k) or 0), n3(b.e.Transparency and keyed(b.e.Transparency, k) or 0), n3(b.e.LightEmission or 0) }, " "))
			end
		end
	end
end

-- кости подробной модели: у зверя спина, колени, стопы, пасть (BeastPose), у великана локти, пальцы, лицо (GiantPose)
local bones, above = {}, {}
do
	local sk = require("GiantPose").skeleton(KIND == "Golem" and "forest" or string.lower(KIND)) or require("BeastPose").skeleton(KIND == "Boar")
	above = sk.up
	for name, at in pairs(sk.at) do
		local b = Instance.new("Bone")
		b.Name, pivot[name] = name, B0 * CFrame.new(at * s)
		b.WorldCFrame = pivot[name]
		b.Parent = model.HD.Creep
		bones[name] = b
	end
end
local function creature(white)
	local out = {}
	local bodyMove = B0 * joints.Body.Transform * B0:Inverse()
	local function moved(name)
		if name == "Body" then
			return bodyMove
		end
		local up = above[name] and moved(above[name]) or joints[name].Part0 ~= body and moved(joints[name].Part0.Name) or bodyMove
		return up * pivot[name] * (bones[name] or joints[name]).Transform * pivot[name]:Inverse()
	end
	local names = { Body = true }
	for name in pairs(next(bones) and bones or joints) do
		names[name] = true
	end
	for name in pairs(names) do
		local cf = B0:Inverse() * moved(name) * B0
		local p = cf.Position / s
		table.insert(out, name .. "," .. vec(p) .. "," .. vec(cf.RightVector) .. "," .. vec(cf.UpVector))
	end
	-- стоящая лапа не должна ехать по земле: сравниваем стопу с местом, где она встала
	local st = STRIDER
	if st and st.gait then
		for paw, p in pairs(st.gait.paw) do
			if p.plant then
				local at = (root.CFrame * ROOT0:Inverse() * moved("Paw" .. paw) * pivot["Paw" .. paw]).Position
				local off = V3(at.X - p.plant.X, 0, at.Z - p.plant.Z).Magnitude / s
				SLIP[1], SLIP[2], SLIP[3] = math.max(SLIP[1], off), SLIP[2] + off, SLIP[3] + 1
			end
		end
	end
	print("C " .. n3(s) .. " " .. (white and 1 or 0) .. " " .. frameOf(root.CFrame * ROOT0:Inverse() * B0) .. " " .. table.concat(out, ";"))
end

local peak = { 0, 0 }
SLIP = { 0, 0, 0 }
do
	local Beast = require("BeastPose")
	local move = Beast.move
	Beast.move = function(st, ...)
		STRIDER = st
		return move(st, ...)
	end
end
local function dump()
	dumpBits()
	for _, b in ipairs(workspace:FindFirstChild("StrikeFx"):GetChildren()) do
		if b.Name == "FxCard" and b.Enabled then
			local im = b:FindFirstChildOfClass("ImageLabel")
			local cell = im.ImageRectSize.X
			local grid = math.floor(1024 / cell + 0.5)
			local frame = im.ImageRectOffset.Y / cell * grid + im.ImageRectOffset.X / cell
			print("F " .. table.concat({ string.sub(texOf(im.Image), 2), vec(b.Adornee.WorldPosition), n3(b.Size.X.Scale), "255,255,255", n3(-im.Rotation), "0", n3(im.ImageTransparency), "0", n3(b.Brightness), math.floor(frame), 0, "0,0,0", n3(b.StudsOffset.Z), grid }, " "))
		elseif b.ClassName == "Beam" and b.Enabled then
			local a0, a1 = b.Attachment0.WorldCFrame, b.Attachment1.WorldCFrame
			if b.FaceCamera == false then
				print("Q " .. table.concat({ texOf(b.Texture), vec((a0.Position + a1.Position) / 2), vec(a0.RightVector), vec(a0.UpVector), n3(b.Width0), rgb(b.Color), n3(b.Transparency), n3(b.LightEmission), n3((a0.Position - a1.Position).Magnitude), n3(b.Brightness or 1) }, " "))
			else
				local p0, p3 = a0.Position, a1.Position
				print("B " .. table.concat({ texOf(b.Texture or ""), vec(p0), vec(p0 + a0.RightVector * b.CurveSize0), vec(p3 - a1.RightVector * b.CurveSize1), vec(p3), n3(b.Width0), n3(b.Width1), rgb(b.Color), n3(b.Transparency), n3(b.LightEmission), n3(b.ZOffset or 0), n3(b.Brightness or 1) }, " "))
			end
		elseif string.sub(b.Name, 1, 3) == "Fx_" then
			print("M " .. table.concat({ b.Name, frameOf(b.CFrame), vec(b.Size), rgb(b.Color), n3(b.Transparency) }, " "))
		elseif b.ClassName == "Part" then
			print("P " .. table.concat({ b.Shape.Name, b.Material.Name, frameOf(b.CFrame), vec(b.Size), rgb(b.Color), n3(b.Transparency) }, " "))
		end
	end
	for _, a in ipairs(workspace.Terrain:GetChildren()) do
		local l = a:FindFirstChildOfClass("PointLight")
		if l then
			print("LT " .. table.concat({ vec(a.WorldPosition), rgb(l.Color), n3(l.Range), n3(l.Brightness) }, " "))
		end
	end
	local beams, parts = Fx.count()
	peak[1], peak[2] = math.max(peak[1], beams), math.max(peak[2], parts)
end

------------------------------------------------------------------
-- Сцены. Герой в нуле смотрит на -Z, существо перед ним
------------------------------------------------------------------
local RunService = game:GetService("RunService")
model:SetAttribute("FloorY", 0) -- как на Арене: пол ровный
require("CreepLife")
local function attrs(t)
	for _, a in ipairs({ "Move", "WindupAt", "WindupLen", "StrikeAt", "ExposedUntil", "StunUntil", "DashUntil", "HurtAt" }) do
		if t[a] ~= nil then
			model:SetAttribute(a, t[a] or nil)
		end
	end
end
local function facing(x, z, tx, tz) -- корень существа: стоит в x, z и смотрит на tx, tz
	return CFrame.lookAt(V3(x, stand, z), V3(tx, stand, tz))
end
-- plays: { t, f }; hero(t) -> класс, поза, клинок, сдвиг; beast(t) -> рамка корня
-- drive(t, dt) — существо ведёт сама сцена, а не CreepLife
local function scene(name, title, length, plays, hero, beast, track, drive)
	print("CLIP " .. name .. "|" .. title)
	local eye, goal = track and track(0), track and select(2, track(0))
	if not track then
		eye, goal = VIEW[name][1], VIEW[name][2]
	end
	camera(eye, goal)
	print("VIEW " .. vec(eye) .. " " .. vec(goal))
	peak = { 0, 0 }
	attrs({ WindupAt = false, StrikeAt = false, DashUntil = 0, ExposedUntil = 0, StunUntil = 0 })
	root.CFrame = beast(0)
	for _ = 1, 30 do
		__NOW += 1 / 30
		RunService.PreSimulation:__fire(1 / 30)
	end
	local base, white = __NOW, -1
	for f = 0, math.floor(length * FPS) do
		local t = f / FPS
		__NOW = base + t
		for _, q in ipairs(plays) do
			if not q.done and t >= q[1] then
				q.done = true
				if q[2]() == "white" then
					white = __NOW + 0.09
				end
			end
		end
		root.CFrame = beast(t)
		if drive then
			drive(t, 1 / FPS)
		else
			RunService.PreSimulation:__fire(1 / FPS)
		end
		Fx.step(__NOW)
		local class, pose, blade, at = hero(t)
		bodyFrame("x", pose, blade, class, at)
		creature(__NOW < white or __NOW < (WHITE or 0))
		if track then
			local pos, look, fov = track(t)
			camera(pos, look)
			print("V " .. vec(pos) .. " " .. vec(look) .. " " .. (fov or 50))
		end
		dump()
	end
	table.clear(bits)
	__NOW += 60
	Fx.step(__NOW)
	local beams, parts, left = Fx.count()
	assert(beams == 0 and parts == 0, "эффект не убрал за собой: " .. name .. " " .. beams .. " " .. parts .. " " .. left)
	print(string.format("PEAK %d %d", peak[1], peak[2]))
	if track then
		print(string.format("SLIP стопа от места опоры: в среднем %.3f, самое большее %.3f", SLIP[2] / math.max(1, SLIP[3]), SLIP[1]))
	end
	SLIP = { 0, 0, 0 }
end

local HERO = CFrame.new(0, 3, 0)
-- серия из трёх ударов по существу на расстоянии d
local function combo(class, title, d)
	local mage = class == "mage"
	local beats = { { 0.3, 1 }, { 0.8, 2 }, { 1.3, 3 } }
	local plays = {}
	for i, b in ipairs(beats) do
		local fly = mage and 0.1 or 0
		table.insert(plays, { b[1] + 0.09, function()
			Show.strike(class, b[2], HERO)
			if mage then
				Show.staffShot(V3(0, 4, -3), V3(0, 2.5, -d + 1.5), b[2])
			end
		end })
		table.insert(plays, { b[1] + 0.12 + fly, function()
			local power = b[2] == 3 and 1.5 or 1
			Punch.hit(model, V3(0, 2.5, -d), { dir = V3(0, 0, -1), power = power, colors = { Show.PAL[class].core, Show.PAL[class].accent } })
			model:SetAttribute("HurtAt", __NOW)
			return "white"
		end })
	end
	local now, prev, last
	scene("hero." .. class, title, 4.6, plays, function(t)
		for i = #beats, 1, -1 do
			if t >= beats[i][1] then
				if now ~= i then
					prev = now and t - beats[now][1] < P.length(P.strikeOf(class, beats[now][2])) and last or nil
					now = i
				end
				local st, at = P.strikeOf(class, beats[i][2]), t - beats[i][1]
				if at >= P.length(st) then
					break
				end
				local pose, blade = P.sample(st, at)
				pose.blade = blade
				if prev and at < 0.07 then
					pose = P.mix(prev, pose, at / 0.07)
				end
				last = pose
				return class, pose, pose.blade
			end
		end
		return class, {}, mage and 0 or 90
	end, function()
		return facing(0, -d, 0, 0)
	end)
end

-- Прогулка: keys — { t, скорость, разворот в градусах за секунду }; side — откуда смотрит камера
local function stroll(name, title, length, keys, eye)
	local places, at, yaw, x, z = {}, 0, 0, 0, 0
	for f = 0, math.floor(length * FPS) + 1 do
		places[f] = CFrame.new(x, stand, z) * CFrame.Angles(0, yaw, 0)
		local t = f / FPS
		local i = 1
		while i < #keys - 1 and t >= keys[i + 1][1] do
			i += 1
		end
		local a, b = keys[i], keys[i + 1]
		local k = math.clamp((t - a[1]) / (b[1] - a[1]), 0, 1)
		local v, w = a[2] + (b[2] - a[2]) * k, math.rad(a[3] + (b[3] - a[3]) * k)
		yaw += w / FPS
		x, z = x - math.sin(yaw) * v / FPS, z - math.cos(yaw) * v / FPS
		at += 1
	end
	local function place(t)
		return places[math.clamp(math.floor(t * FPS + 0.5), 0, #places)]
	end
	scene(name, title, length, {}, function()
		return "rogue", {}, 90, V3(0, 0, 300)
	end, place, function(t)
		local p = place(t).Position
		p = V3(p.X, 0, p.Z)
		return p + eye * s, p + V3(0, giantView or 1.35, 0) * s
	end)
end

-- Выход зверя на Арене: времена, путь, рев и камера как в TrialBoss
-- start — с какой секунды показа снимать
local function entrance(name, title, start)
	local Bosses, Beast, Creep, Giant = require("TrialBosses"), require("BeastPose"), require("CreepShow"), require("GiantPose")
	local giant = KIND == "Golem" or KIND == "Troll"
	local T = Bosses.Full
	local boar = KIND == "Boar"
	local list = {}
	for bone, b in pairs(bones) do
		list[bone] = { b, CFrame.new(), CFrame.new() }
	end
	local actor = giant and { kind = string.lower(KIND), height = stand, phase = 0.1 } or Beast.actor(model, boar, s, list)
	local rig = { look = giant and actor.kind or boar and "boar" or "wolf", scale = s, height = stand }
	local high = giant and stand + 4 or stand + 2.2 * s
	local from = start or T.walk[1]
	local shout = T.roar[1] + (T.roar[2] - T.roar[1]) * 0.36
	local function home(t)
		local away = Bosses.walk(rig, math.clamp((t + from - T.walk[1]) / (T.walk[2] - T.walk[1]), 0, 1))
		return CFrame.new(0, 0, away)
	end
	actor.onStep = giant and function(at, power)
		Creep.stomp(at, 0.75 * power, 0, true)
	end or function(_, at, fast)
		if fast > 0.3 then
			Creep.paw(V3(at.X, 0, at.Z), V3(0, 0, 1), s, true)
		end
	end
	local mouth = giant and { 2.8, -1.7, 0 } or boar and { 0.2, -2.6, 8 } or { 0.55, -2.9, 14 }
	local act = { s = s, big = giant, hit = giant and V3(0, 0, -5) or nil, floor = 0, len = 0.42, time = 0.6, cf = function()
		return CFrame.new()
	end, mouth = function()
		return CFrame.new(0, stand + mouth[1] * s, mouth[2] * s) * CFrame.Angles(math.rad(mouth[3]), 0, 0)
	end }
	scene(name, title, T.length - from + 0.4, {
		{ shout - from - 0.42, function() Creep.gather(act) end },
		{ shout - from, function() Creep.slam(act) end },
		{ shout - from + 0.12, function() Creep.howl(act) end },
	}, function()
		return "rogue", {}, 90, V3(0, 0, -17), true
	end, function(t)
		return home(t) * CFrame.new(0, stand, 0)
	end, function(t)
		local now, boss = t + from, home(t).Position
		local shake = now > shout and math.exp(-(now - shout) * 4) * 0.5 or 0
		local jolt = V3(math.sin(t * 71), math.sin(t * 83 + 1), 0) * shake
		if now < T.name then
			local a = math.clamp((now - T.walk[1] - 0.5) / (T.walk[2] + 0.05 - T.walk[1] - 0.5), 0, 1)
			a = a * a * (3 - 2 * a)
			return boss + V3(high * 0.35, 0.8 + a * high * 0.62, -(high * 1.15 + 4.4)), boss + V3(0, 0.5 + a * (high * 0.86 - 0.5), 0), 62
		elseif now < T.roar[1] - 0.15 then
			local a = (now - T.name) / (T.roar[1] - T.name)
			return boss + V3(-high * 0.45, 1.3, -(high * 1.9 + 5 - a * 1.2)), boss + V3(0, high * 0.42, 0), 62
		end
		if giant then
			return V3(-3, 7.6, -28) + jolt, boss + V3(0, high * 0.62 + 1, 0) + jolt, 56
		end
		local far = high * 1.25 + 4.5
		return boss + V3(-far * 0.5, high * 0.8, -far) + jolt, boss + V3(0.4, high * 0.5, 0) + jolt, 56
	end, function(t, dt)
		if giant then
			local now, lift, side = t + from, 0, 1
			for i, at in ipairs(T.steps) do
				if now > at - 0.4 and now <= at then
					local a = (now - at + 0.4) / 0.4
					lift, side = a < 0.7 and math.sin(a / 0.7 * math.pi / 2) or 1 - (a - 0.7) / 0.3, i % 2 == 0 and 1 or -1
				end
			end
			for name, move in pairs(Giant.act(actor, home(t), __NOW, dt, now - shout + Giant.SLAM_AT, lift, side)) do
				(bones[name] or joints[name]).Transform = name == "Body" and CFrame.new(0, -stand, 0) * move or move
			end
			return
		end
		local body = Beast.act(actor, home(t) * CFrame.new(0, stand, 0), __NOW, dt, t + from - shout + Beast.SLAM_AT)
		joints.Body.Transform = body
	end)
	for _, b in pairs(bones) do
		b.Transform = CFrame.new()
	end
end

local DISC = CFrame.Angles(0, 0, math.rad(90))
local function circle(r, z)
	return { kind = "circle", center = V3(0, 0.15, z), radius = r, cf = CFrame.new(0, 0.15, z) * DISC, ground = flatGround }
end
-- герой отскакивает: сдвиг по времени { t, x, z }
local function dodge(class, steps)
	return function(t)
		local at = V3(steps[1][2], 0, steps[1][3])
		local hop = 0
		for i = 2, #steps do
			local a, b = steps[i - 1], steps[i]
			local k = math.clamp((t - a[1]) / math.max(0.01, b[1] - a[1]), 0, 1)
			local e = k * k * (3 - 2 * k)
			if t > a[1] then
				at = V3(a[2] + (b[2] - a[2]) * e, 0, a[3] + (b[3] - a[3]) * e)
				if a[2] ~= b[2] or a[3] ~= b[3] then
					hop = 1.6 * math.sin(k * math.pi)
				end
			end
		end
		return class, {}, class == "mage" and 0 or 90, at + V3(0, hop, 0)
	end
end
-- один замах и удар существа, zone — что рисует ZoneShow
local function attack(plays, at, move, len, zone, name, after)
	local on = true
	table.insert(plays, { at, function()
		on = true
		if zone then
			Zone.warn(zone, function()
				return on
			end)
		end
		attrs({ Move = move, WindupLen = len, WindupAt = __NOW })
	end })
	table.insert(plays, { at + len, function()
		on = false
		if move == "charge" then
			attrs({ WindupAt = false, DashUntil = __NOW + 0.45 })
		else
			attrs({ WindupAt = false, StrikeAt = __NOW })
		end
		if zone then
			Zone.strike(name, zone, 0.45)
		end
		if after then
			after()
		end
	end })
end

if model:FindFirstChild("ArmR") then
	local v = KIND == "Golem" and 9 or 13
	stroll("beast." .. KIND .. ".walk", "Шаг и бег", 7.5, { { 0, 0, 0 }, { 0.6, 0, 0 }, { 1.2, 5, 0 }, { 3, 5, 0 }, { 3.6, v, 0 }, { 5.2, v, 0 }, { 5.8, 0, 0 }, { 6, 0, 90 }, { 6.9, 0, 90 }, { 7, 0, 0 }, { 7.5, 0, 0 } }, V3(14, 5.5, -7))
	entrance("beast." .. KIND .. ".intro", "Начало боя на арене: выход, топот, удар по земле и рев")
else
	local k = s * (KIND == "Boar" and 0.8 or 1)
	stroll("beast." .. KIND .. ".walk", "Шаг, рысь и бег", 9.4, { { 0, 0, 0 }, { 0.7, 0, 0 }, { 1.1, 3.4 * k, 0 }, { 3.2, 3.4 * k, 0 }, { 3.6, 7 * k, 0 },
		{ 5, 7 * k, 0 }, { 5.5, 17 * k, 0 }, { 7.6, 17 * k, 0 }, { 8.2, 0, 0 }, { 9.4, 0, 0 } }, V3(6.6, 2.1, -1.2))
	stroll("beast." .. KIND .. ".turn", "Повороты на ходу и на месте", 6.4, { { 0, 0, 0 }, { 0.3, 0, 0 }, { 0.6, 9 * k, 0 }, { 1.2, 9 * k, 150 }, { 2.6, 9 * k, 150 }, { 3, 3.4 * k, 0 },
		{ 3.3, 0, 0 }, { 3.5, 0, -130 }, { 4.8, 0, -130 }, { 5, 0, 0 }, { 6.4, 0, 0 } }, V3(5.4, 4, 5.4))
	entrance("beast." .. KIND .. ".intro", "Начало боя на арене: выход, рев и удар по земле")
end

if KIND == "Wolf" or KIND == "WolfLeader" then
	if KIND == "Wolf" then
		combo("rogue", "Лиходей: серия из трёх ударов", 5.4)
	end
	local plays, d = {}, KIND == "Wolf" and 5 or 5.8
	attack(plays, 0.2, "melee", 0.9)
	attack(plays, 1.9, "melee", 0.9)
	scene("beast." .. KIND, KIND == "Wolf" and "Волк: бросок и когти" or "Вожак: бросок и когти", 3.7, plays, dodge("rogue", { { 0, 0, 0.6 }, { 1.12, 0, 0.6 }, { 1.4, 0, 2 }, { 1.8, 0, 0.6 }, { 2.82, 0, 0.6 }, { 3.1, 0, 2 } }), function()
		return facing(0, -d, 0, 0)
	end)
elseif KIND == "Boar" then
	combo("necro", "Повелитель мёртвых: серия из трёх ударов", 6.6)
	local plays = {}
	attack(plays, 0.3, "charge", 1, { kind = "charge", center = V3(0, 0.15, -4), cf = CFrame.lookAt(V3(0, 0.15, -4), V3(0, 0.15, 5)), size = V3(6, 0.2, 25), ground = flatGround }, "charge")
	scene("beast.Boar", "Кабан: разбег и каменная гряда за ним", 3, plays, dodge("necro", { { 0, 0, 2 }, { 0.95, 0, 2 }, { 1.35, -7, 2 } }), function(t)
		return facing(0, -14 + 21 * math.clamp((t - 1.3) / 0.42, 0, 1), 0, 40)
	end)
	plays = {}
	attack(plays, 0.2, "charge", 1)
	scene("beast.Boar.dig", "Кабан вблизи: роет землю и срывается с места", 1.4, plays, dodge("necro", { { 0, 0, 60 } }), function(t)
		return facing(0, -14 + 21 * math.clamp((t - 1.2) / 0.42, 0, 1), 0, 40)
	end)
	-- сбоку, камера едет следом: видно замах, скок и удар клыками целиком
	plays = {}
	attack(plays, 0.4, "charge", 1)
	local function ran(t)
		return -14 + 21 * math.clamp((t - 1.4) / 0.42, 0, 1)
	end
	scene("beast.Boar.side", "Кабан сбоку: замах, таран, удар клыками", 3.2, plays, dodge("necro", { { 0, 0, 60 } }), function(t)
		return facing(0, ran(t), 0, 80)
	end, function(t)
		return V3(-12.5, 3.4, ran(t) + 1.5), V3(0, 2.3, ran(t) + 0.6)
	end)
elseif KIND == "Golem" then
	combo("mage", "Маг: серия из трёх ударов", 13)
	local plays = {}
	attack(plays, 0.2, "slam", 1.1, circle(9, -8), "slam", function()
		attrs({ ExposedUntil = __NOW + 1.4 })
	end)
	scene("beast.Golem.slam", "Каменный голем: удар кулаками о землю", 3, plays, dodge("mage", { { 0, 0, -2 }, { 0.8, 0, -2 }, { 1.25, 0, 5 } }), function()
		return facing(0, -8, 0, 0)
	end)
	plays = {}
	attack(plays, 0.2, "throw", 1.3, circle(4.5, 0), "slam")
	scene("beast.Golem.throw", "Каменный голем: собирает валун и бросает", 3, plays, dodge("mage", { { 0, 0, 0 }, { 1.05, 0, 0 }, { 1.45, -8, -1 } }), function()
		return facing(0, -17, 0, 0)
	end)
else
	local plays = {}
	attack(plays, 0.2, "melee", 0.9)
	scene("beast.Troll.club", "Мостовой тролль: дубиной сверху", 2.4, plays, dodge("rogue", { { 0, 0, 0 }, { 0.8, 0, 0 }, { 1.15, 4.5, 1.5 } }), function()
		return facing(0, -7, 0, 0)
	end)
	plays = {}
	attack(plays, 0.2, "sweep", 1.2, { kind = "sweep", center = V3(0, 0.15, -3), cf = CFrame.lookAt(V3(0, 0.15, -3), V3(0, 0.15, 5)), size = V3(20, 0.2, 11.5), ground = flatGround }, "sweep")
	scene("beast.Troll.sweep", "Мостовой тролль: размах", 2.8, plays, dodge("rogue", { { 0, 0, 0 }, { 0.95, 0, 0 }, { 1.4, 0, 6 } }), function()
		return facing(0, -8.5, 0, 0)
	end)
	plays = {}
	attack(plays, 0.2, "roar", 1, circle(14, -8.5), "roar")
	scene("beast.Troll.roar", "Мостовой тролль: рёв", 2.8, plays, dodge("rogue", { { 0, 0, 0 }, { 0.8, 0, 0 }, { 1.3, 0, 8 } }), function()
		return facing(0, -8.5, 0, 0)
	end)
end

-- Каждый босс Арены со своим почерком (BossFx): конец показа и удар в бою
local LEVELS = { Wolf = { 1, 2 }, Boar = { 3, 7 }, WolfLeader = { 4, 8 }, Golem = { 5, 9 }, Troll = { 6, 10 } }
local Creep, Rules = require("CreepShow"), require("TrialRules")
for _, level in ipairs(LEVELS[KIND]) do
	Creep.arena(level)
	local title, id = Rules.Levels[level].name, string.format("boss.%02d", level)
	entrance(id .. ".intro", title .. ": рев перед боем", 10.2)
	local plays, len, hero, beast, view = {}, 2.2, dodge("rogue", { { 0, 0, 0.6 }, { 0.8, 0, 0.6 }, { 1.05, 3.4, 2.4 } }), nil, nil
	if KIND == "Boar" then
		attack(plays, 0.2, "charge", 1, { kind = "charge", center = V3(0, 0.15, -4), cf = CFrame.lookAt(V3(0, 0.15, -4), V3(0, 0.15, 5)), size = V3(6, 0.2, 25), ground = flatGround }, "charge")
		len, hero, view = 2.7, dodge("rogue", { { 0, 0, 2 }, { 0.85, 0, 2 }, { 1.25, -7, 2 } }), { V3(15.5, 6, 4), V3(0, 1.6, -1.5) }
		beast = function(t)
			return facing(0, -14 + 21 * math.clamp((t - 1.2) / 0.42, 0, 1), 0, 40)
		end
	elseif KIND == "Golem" then
		attack(plays, 0.2, "slam", 1.1, circle(9, -8), "slam")
		len, hero, view = 2.8, dodge("rogue", { { 0, 0, -2 }, { 0.8, 0, -2 }, { 1.25, 0, 5 } }), VIEW["beast.Golem.slam"]
		beast = function()
			return facing(0, -8, 0, 0)
		end
	elseif KIND == "Troll" then
		attack(plays, 0.1, "melee", 0.7)
		attack(plays, 1.8, "sweep", 1.1, { kind = "sweep", center = V3(0, 0.15, -3), cf = CFrame.lookAt(V3(0, 0.15, -3), V3(0, 0.15, 5)), size = V3(20, 0.2, 11.5), ground = flatGround }, "sweep")
		len, hero, view = 4, dodge("rogue", { { 0, 0, 0 }, { 0.5, 0, 0 }, { 0.8, 4.5, 1.5 }, { 2.3, 4.5, 1.5 }, { 2.7, 3, 7 } }), VIEW["beast.Troll.sweep"]
		beast = function()
			return facing(0, -8, 0, 0)
		end
	else
		local d = KIND == "Wolf" and 5 or 5.8
		attack(plays, 0.1, "melee", 0.55)
		attack(plays, 1.5, "melee", 0.55)
		len, view = 3, VIEW["beast." .. KIND]
		hero = dodge("rogue", { { 0, 0, 0.6 }, { 0.62, 0, 0.6 }, { 0.85, 0, 1.6 } })
		beast = function()
			return facing(0, -d, 0, 0)
		end
	end
	VIEW[id .. ".fight"] = view
	scene(id .. ".fight", title .. ": удар в бою", len, plays, hero, beast)
end
Creep.arena(nil)

------------------------------------------------------------------
-- Настоящий бой: думает Server.Trials.Monsters, герой ходит и бьёт, камера за спиной игрока
------------------------------------------------------------------
-- Ноги Humanoid здесь приблизительные: разгон и разворот к направлению бега, как у Roblox с AutoRotate.
local DUEL = {
	Wolf = { 1, "Wolf" }, WolfLeader = { 4, "WolfLeader" }, Boar = { 3, "Boar" }, Golem = { 5, "Golem" }, Troll = { 6, "Troll" },
}
local function duel(name, title, length, plan)
	local Monsters = require("Monsters")
	local level, id = DUEL[KIND][1], DUEL[KIND][2]
	local mspec = Rules.Monsters[id]
	Creep.arena(level)
	local later, delayWas = {}, task.delay
	task.delay = function(t, f)
		table.insert(later, { __NOW + t, f })
	end
	local lift = require("TrialBosses").CameraLift[level] or 0
	local x, z, yaw, vx, vz = 0, -20, math.pi, 0, 0
	local goal
	local hum = { Health = 1e6, MaxHealth = 1e6, WalkSpeed = mspec.speed, AutoRotate = true }
	function hum:MoveTo(p)
		goal = p
	end
	function hum:TakeDamage() end
	local folder = Instance.new("Folder")
	folder.Parent = workspace
	local m = {
		kind = id, spec = mspec, model = model, root = root, hum = hum, head = model.Head, headColor = model.Head.Color, folder = folder,
		floorY = 0, pack = {}, flank = 0, nextAttack = __NOW + 1.2, stunUntil = 0, exposedUntil = 0, retreatUntil = 0, backAt = 0, arcUntil = __NOW + 3, lastHurt = 0, hits = {},
		steadyUntil = 0, attacks = 0, dead = false, stand = stand, hold = {}, trail = {}, airUntil = 0,
	}
	m.pack[1] = m
	m.center, m.leash = V3(0, 0, -3), 40
	local hero = { x = 0, z = 0, yaw = 0, vx = 0, vz = 0 }
	local heroRoot = { Position = V3(0, 3, 0) }
	local heroes = { { player = "ilias", root = heroRoot } }
	local Players = game:GetService("Players")
	local playersWas = rawget(Players, "GetPlayers")
	rawset(Players, "GetPlayers", function()
		return { { Character = { FindFirstChild = function() return heroRoot end } } }
	end)
	local bites, cuts, on = 0, 0, false
	local api = {
		damageHero = function()
			bites += 1
		end,
		broadcast = function() end,
	}
	local swing, swungAt, combo = nil, -9, 0
	local y, camYaw, thought, zone = 0, 0, -9, nil
	local plays = {}
	local base
	local function advance(t, dt)
		base = base or __NOW - t
		for i = #later, 1, -1 do
			if __NOW >= later[i][1] then
				local f = table.remove(later, i)[2]
				f()
			end
		end
		-- герой: plan(t, расстояние, замахивается ли) -> куда идти относительно существа (вперёд, вбок), бить ли
		local dx, dz = x - hero.x, z - hero.z
		local dist = math.max(0.01, math.sqrt(dx * dx + dz * dz))
		local ahead, aside, hit = plan(t, dist, m.windupUntil and m.windupUntil - __NOW, m)
		local ux, uz = dx / dist, dz / dist
		local wx, wz = (ux * ahead - uz * aside) * 16, (uz * ahead + ux * aside) * 16
		hero.vx += (wx - hero.vx) * math.min(1, dt * 12)
		hero.vz += (wz - hero.vz) * math.min(1, dt * 12)
		hero.x, hero.z = hero.x + hero.vx * dt, hero.z + hero.vz * dt
		local rim = math.sqrt(hero.x ^ 2 + (hero.z + 3) ^ 2)
		if rim > 34 then -- стена арены
			hero.x, hero.z = hero.x * 34 / rim, (hero.z + 3) * 34 / rim - 3
		end
		local face = math.atan2(-dx, -dz)
		hero.yaw += ((face - hero.yaw + math.pi) % (2 * math.pi) - math.pi) * math.min(1, dt * 14)
		camYaw += ((face - camYaw + math.pi) % (2 * math.pi) - math.pi) * math.min(1, dt * 3.2)
		heroRoot.Position = V3(hero.x, 3, hero.z)
		if hit and __NOW - swungAt >= 0.45 then
			combo = __NOW - swungAt < 0.9 and combo % 3 + 1 or 1
			swungAt, swing = __NOW, combo
			local n = combo
			task.delay(0.09, function()
				Show.strike("rogue", n, CFrame.new(hero.x, 3, hero.z) * CFrame.Angles(0, hero.yaw, 0))
			end)
			task.delay(0.12, function()
				local d = V3(x - hero.x, 0, z - hero.z)
				if d.Magnitude < 9 and Monsters.damage(m, 10, d.Unit, n == 3 and "medium" or "weak", false, "ilias") > 0 then
					cuts += 1
					WHITE = __NOW + 0.09
					Punch.hit(model, root.Position, { dir = d.Unit, power = n == 3 and 1.5 or 1, colors = { Show.PAL.rogue.core, Show.PAL.rogue.accent } })
				end
			end)
		end
		-- существо
		if __NOW - thought >= 0.1 then
			thought = __NOW
			Monsters.think(m, __NOW, heroes, api)
			if m.telegraph and not zone then
				zone = m.telegraph
				local mine = zone
				local round = m.spec.behavior == "slam"
				Zone.warn(round and circle(m.spec.radius, 0) and { kind = "circle", center = mine.Position, radius = m.spec.radius, cf = mine.CFrame, ground = flatGround }
					or { kind = m.spec.behavior == "charge" and "charge" or "sweep", center = mine.Position, cf = mine.CFrame, size = mine.Size, ground = flatGround }, function()
					return m.telegraph == mine
				end)
			elseif not m.telegraph then
				zone = nil
			end
		end
		local push
		for _, c in ipairs(root:GetChildren()) do
			if c.ClassName == "LinearVelocity" then
				push = c.VectorVelocity
			end
		end
		if push then
			vx, vz = push.X, push.Z
			y = math.min(1.2, y + push.Y * dt)
		else
			local gx, gz = 0, 0
			if goal then
				local ex, ez = goal.X - x, goal.Z - z
				local far = math.sqrt(ex * ex + ez * ez)
				if far > 0.6 then
					gx, gz = ex / far * hum.WalkSpeed, ez / far * hum.WalkSpeed
				end
			end
			vx += (gx - vx) * math.min(1, dt * 14)
			vz += (gz - vz) * math.min(1, dt * 14)
			if hum.AutoRotate and (gx ~= 0 or gz ~= 0) then
				local want = math.atan2(-gx, -gz)
				yaw += ((want - yaw + math.pi) % (2 * math.pi) - math.pi) * math.min(1, dt * 12)
			end
			y = math.max(0, y - 14 * dt)
		end
		x, z = x + vx * dt, z + vz * dt
	end
	local last = 0
	local was = root.CFrame
	TRACE = {}
	scene(name, title, length, plays, function(t)
		local st = swing and P.strikeOf("rogue", swing)
		local at = __NOW - swungAt
		HERO_AT = CFrame.new(hero.x, 3.05, hero.z) * CFrame.Angles(0, hero.yaw, 0)
		if st and at < P.length(st) then
			local pose, blade = P.sample(st, at)
			return "rogue", pose, blade
		end
		-- бежит: ноги и руки по скорости
		local v = math.sqrt(hero.vx ^ 2 + hero.vz ^ 2) / 16
		local a = math.sin(t * 13) * 40 * v
		return "rogue", { rh = { a, 0, 0 }, lh = { -a, 0, 0 }, rs = { -a * 0.7, 0, 0 }, ls = { a * 0.7, 0, 0 } }, 90
	end, function(t)
		if t > last then
			root.CFrame = CFrame.new(x, stand + y, z) * CFrame.Angles(0, yaw, 0) -- startAttack сам ставит взгляд
			local before = root.CFrame
			advance(t, t - last)
			if root.CFrame ~= before then
				local l = root.CFrame.LookVector
				yaw = math.atan2(-l.X, -l.Z)
			end
			last = t
		elseif t == 0 then
			m.nextAttack = __NOW + 1.2
		end
		return CFrame.new(x, stand + y, z) * CFrame.Angles(0, yaw, 0)
	end, function(t)
		if SIDE then -- сбоку, рядом с существом: для проверки движений
			local mid = V3((x * 2 + hero.x) / 3, 1.6 * s, (z * 2 + hero.z) / 3)
			return mid + V3(math.cos(camYaw), 0, -math.sin(camYaw)) * 11 * (giantView and 1.7 or 1) + V3(0, 2, 0), mid, 50
		end
		local back = V3(math.sin(camYaw), 0, math.cos(camYaw))
		local at = V3(hero.x, 4.5, hero.z)
		return at + back * 11.5 + V3(0, 4.6 + lift, 0), at + V3(0, lift, 0), 70
	end)
	print("PEAK " .. name .. " укусов " .. bites .. " ударов героя " .. cuts)
	HERO_AT = nil
	rawset(Players, "GetPlayers", playersWas)
	for _, q in ipairs(later) do -- иначе толчок последнего удара остаётся на существе и уносит его в следующем бою
		q[2]()
	end
	task.delay = delayWas
	folder:Destroy()
	Creep.arena(nil)
end
-- игрок сначала смотрит и получает, потом бьёт серией, потом убегает и снова бьёт
local function player(t, dist, windup)
	if t < 4.5 then
		return 0, 0, false
	elseif t < 8.5 then
		return dist > 4.5 and 1 or 0, 0, dist < 7
	elseif t < 11.5 then
		return -0.55, 0.8, false
	end
	return dist > 4.5 and 1 or 0, 0.25, dist < 7
end
duel("duel." .. KIND, Rules.Levels[DUEL[KIND][1]].name .. ": бой", 15, player)
