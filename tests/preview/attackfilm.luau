--!nocheck
-- Ролик атак без Studio: настоящие StrikeFx, SkillShow, ZoneShow, CreepShow, CreepLife, SkillPoses и существо из
-- Heroes/Creeps на заглушке Roblox. Собирает и запускает tests/preview/attackfilm.py, рисует attackfilm.mjs.
-- Печатает по кадру: B лента, P деталь, M сетка, Q картинка, L частица, C существо (рамка тела и кости), H тело героя.
local Shapes, HDModels, Config = require("CreepShapes"), require("HDModels"), require("Config")
local Fx, Show, Zone, P, Punch = require("StrikeFx"), require("SkillShow"), require("ZoneShow"), require("SkillPoses"), require("HitPunch")
local FPS = 30
local V3 = Vector3.new
local KIND = ({ Creep_Wolf = "Wolf", Creep_WolfLeader = "WolfLeader", Creep_Boar = "Boar", Creep_Golem = "Golem", Creep_Troll = "Troll" })[LOOK]
local spec = Config.Creeps[KIND]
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
local function texOf(id)
	for key, v in pairs(Fx.TEX) do
		if v == id then
			return key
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
		if a and self.Speed then
			table.insert(bits, { e = self, at = __NOW, p = a.WorldPosition or a.Position or V3(0, 0, 0), v = (v.Magnitude > 0.01 and v.Unit or V3(0, 1, 0)) * bitRng:NextNumber(self.Speed[1], self.Speed[2]),
				life = bitRng:NextNumber(self.Lifetime[1], self.Lifetime[2]), rot = bitRng:NextNumber(0, 360), spin = self.RotSpeed and bitRng:NextNumber(self.RotSpeed[1], self.RotSpeed[2]) or 0, last = __NOW })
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
			if tex ~= "-" then
				print("L " .. table.concat({ tex, vec(b.p), n3(keyed(b.e.Size, k)), rgb(b.e.Color), n3(b.rot + b.spin * k * b.life), n3(b.e.Squash and keyed(b.e.Squash, k) or 0), n3(b.e.Transparency and keyed(b.e.Transparency, k) or 0), n3(b.e.LightEmission or 0) }, " "))
			end
		end
	end
end

-- кости зверя: спина, колени, стопы, пасть (BeastPose). У великанов кости повторяют суставы
local bones, above = {}, {}
if model:FindFirstChild("ArmR") == nil then
	local sk = require("BeastPose").skeleton(KIND == "Boar")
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
	print("C " .. n3(s) .. " " .. (white and 1 or 0) .. " " .. frameOf(root.CFrame * ROOT0:Inverse() * B0) .. " " .. table.concat(out, ";"))
end

local peak = { 0, 0 }
local function dump()
	dumpBits()
	for _, b in ipairs(workspace:FindFirstChild("StrikeFx"):GetChildren()) do
		if b.ClassName == "Beam" and b.Enabled then
			local a0, a1 = b.Attachment0.WorldCFrame, b.Attachment1.WorldCFrame
			if b.FaceCamera == false then
				print("Q " .. table.concat({ texOf(b.Texture), vec((a0.Position + a1.Position) / 2), vec(a0.RightVector), vec(a0.UpVector), n3(b.Width0), rgb(b.Color), n3(b.Transparency), n3(b.LightEmission) }, " "))
			else
				local p0, p3 = a0.Position, a1.Position
				print("B " .. table.concat({ texOf(b.Texture or ""), vec(p0), vec(p0 + a0.RightVector * b.CurveSize0), vec(p3 - a1.RightVector * b.CurveSize1), vec(p3), n3(b.Width0), n3(b.Width1), rgb(b.Color), n3(b.Transparency), n3(b.LightEmission), n3(b.ZOffset or 0) }, " "))
			end
		elseif string.sub(b.Name, 1, 3) == "Fx_" then
			print("M " .. table.concat({ b.Name, frameOf(b.CFrame), vec(b.Size), rgb(b.Color), n3(b.Transparency) }, " "))
		elseif b.ClassName == "Part" then
			print("P " .. table.concat({ b.Shape.Name, b.Material.Name, frameOf(b.CFrame), vec(b.Size), rgb(b.Color), n3(b.Transparency) }, " "))
		end
	end
	local beams, parts = Fx.count()
	peak[1], peak[2] = math.max(peak[1], beams), math.max(peak[2], parts)
end

------------------------------------------------------------------
-- Сцены. Герой в нуле смотрит на -Z, существо перед ним
------------------------------------------------------------------
local RunService = game:GetService("RunService")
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
local function scene(name, title, length, plays, hero, beast)
	print("CLIP " .. name .. "|" .. title)
	camera(VIEW[name][1], VIEW[name][2])
	print("VIEW " .. vec(VIEW[name][1]) .. " " .. vec(VIEW[name][2]))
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
		RunService.PreSimulation:__fire(1 / FPS)
		Fx.step(__NOW)
		local class, pose, blade, at = hero(t)
		bodyFrame("x", pose, blade, class, at)
		creature(__NOW < white)
		dump()
	end
	table.clear(bits)
	__NOW += 60
	Fx.step(__NOW)
	local beams, parts, left = Fx.count()
	assert(beams == 0 and parts == 0, "эффект не убрал за собой: " .. name .. " " .. beams .. " " .. parts .. " " .. left)
	print(string.format("PEAK %d %d", peak[1], peak[2]))
end

local HERO = CFrame.new(0, 3, 0)
-- серия из трёх ударов и сильный по существу на расстоянии d
local function combo(class, title, d)
	local mage = class == "mage"
	local beats = { { 0.3, 1 }, { 0.8, 2 }, { 1.3, 3 }, { 2.4, "charge" }, { 3.05, "heavy" } }
	local plays = {}
	for i, b in ipairs(beats) do
		if b[2] ~= "charge" then
			local fly = mage and 0.1 or 0
			table.insert(plays, { b[1] + 0.09, function()
				Show.strike(class, b[2], HERO)
				if mage then
					Show.staffShot(V3(0, 4, -3), V3(0, 2.5, -d + 1.5), b[2])
				end
			end })
			table.insert(plays, { b[1] + 0.12 + fly, function()
				local power = b[2] == "heavy" and 2 or b[2] == 3 and 1.5 or 1
				Punch.hit(model, V3(0, 2.5, -d), { dir = V3(0, 0, -1), power = power, colors = { Show.PAL[class].core, Show.PAL[class].accent } })
				model:SetAttribute("HurtAt", __NOW)
				return "white"
			end })
		end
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

if KIND == "Wolf" or KIND == "WolfLeader" then
	if KIND == "Wolf" then
		combo("rogue", "Лиходей: серия из трёх ударов и сильный удар", 5.4)
	end
	local plays, d = {}, KIND == "Wolf" and 5 or 5.8
	attack(plays, 0.2, "melee", 0.9)
	attack(plays, 1.9, "melee", 0.9)
	scene("beast." .. KIND, KIND == "Wolf" and "Волк: бросок и когти" or "Вожак: бросок и когти", 3.7, plays, dodge("rogue", { { 0, 0, 0.6 }, { 1.12, 0, 0.6 }, { 1.4, 0, 2 }, { 1.8, 0, 0.6 }, { 2.82, 0, 0.6 }, { 3.1, 0, 2 } }), function()
		return facing(0, -d, 0, 0)
	end)
elseif KIND == "Boar" then
	combo("necro", "Повелитель мёртвых: серия и сильный удар", 6.6)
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
elseif KIND == "Golem" then
	combo("mage", "Маг: серия и сильный удар", 13)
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
