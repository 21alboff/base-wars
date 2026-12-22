-- Существа лагерей с надетой моделью: настоящие Heroes/Creeps и CreepLife на заглушке Roblox, без Studio.
-- Собирает и запускает tests/preview/creeps.py (сам по себе файл не работает: нужны shim.luau и модули).
-- Проверяет, что модель встала ровно на каркас из деталей и что каждая кость двигается так же, как сустав,
-- при любом повороте костей в покое. Печатает кадры: «подпись|кость px py pz r00..r22;...».
local Shapes = require("CreepShapes")
local HDModels = require("HDModels")
local Config = require("Config")

local KIND = ({ Creep_Wolf = "Wolf", Creep_WolfLeader = "WolfLeader", Creep_Boar = "Boar", Creep_Golem = "Golem", Creep_Troll = "Troll" })[LOOK]
local spec = Config.Creeps[KIND]

-- заготовка, как её отдаёт загрузчик: другой масштаб, центр в стороне, кости повёрнуты как попало
local store = Instance.new("Folder")
store.Name = "HDModels"
store.Parent = game:GetService("ServerStorage")
local tpl = Instance.new("Model")
tpl.Name = LOOK
local sh, K = Shapes[LOOK], 0.37
local mesh = Instance.new("MeshPart")
mesh.Name = "Creep"
mesh.Size = Vector3.new(sh.size[1], sh.size[2], sh.size[3]) * K
mesh.CFrame = CFrame.new(5, 9, -3)
mesh.Parent = tpl

-- существо появляется раньше, чем скачалась модель: она надевается повторной попыткой
local later = {}
task.delay = function(_, f)
	table.insert(later, f)
end

Config.Creeps.packs = { wolves = { { KIND, 0, 0 } } }
Config.Creeps.camps = { { kind = "wolves", level = 1, x = 150, z = -65 } }
local Creeps = require("Creeps")
Creeps.init({})
Creeps.spawnTrainingCamps()

local model
for _, m in ipairs(workspace:FindFirstChild("Creeps"):GetChildren()) do
	if m:GetAttribute("Creep") then
		model = model or m
	end
end
assert(model, "существо не появилось")
assert(model:FindFirstChild("HD") == nil and model:FindFirstChild("Head").Transparency == 0, "без модели видны детали")
tpl.Parent = store
for _, f in ipairs(later) do
	f()
end
local hd = assert(model:FindFirstChild("HD"), "модель не надета")
local part = hd:FindFirstChild("Creep")
local body = model:FindFirstChild("Body")
local s = spec.scale
local function near(a, b, what)
	assert((a - b).Magnitude < 1e-3, what .. ": " .. a.X .. " " .. a.Y .. " " .. a.Z .. " вместо " .. b.X .. " " .. b.Y .. " " .. b.Z)
end
near(part.Size, Vector3.new(sh.size[1], sh.size[2], sh.size[3]) * s, "размер модели")
near(body.CFrame:PointToObjectSpace(part.Position), Vector3.new(sh.center[1], sh.center[2], sh.center[3]) * s, "место модели")
for _, p in ipairs(model:GetChildren()) do
	assert(not p:IsA("BasePart") or p.Transparency == 1, "деталь каркаса видна: " .. p.Name)
end
assert(part:FindFirstChildOfClass("Weld").Part0 == body and part.Anchored == false, "модель не приварена к телу")

-- кости: место сустава, случайный поворот покоя
local rng = Random.new(3)
local joints, bones, pivot, rest = {}, {}, {}, {}
for _, d in ipairs(model:GetDescendants()) do
	if d.ClassName == "Motor6D" then
		joints[d.Name] = d
		if d.Name ~= "Body" then
			local b = Instance.new("Bone")
			b.Name = d.Name
			pivot[d.Name] = d.Part0.CFrame * d.C0
			rest[d.Name] = pivot[d.Name] * CFrame.Angles(rng:NextNumber(-3, 3), rng:NextNumber(-1, 1), rng:NextNumber(-3, 3))
			b.WorldCFrame = rest[d.Name]
			b.Parent = part
			bones[d.Name] = b
		end
	end
end

require("CreepLife")
local RunService = game:GetService("RunService")
local function camera(cf)
	workspace.CurrentCamera = { CFrame = cf, FieldOfView = 70, ViewportSize = Vector2.new(1280, 720) }
end
camera(CFrame.new(body.Position))

local B0 = body.CFrame
local function moved(name) -- движение кости в мире относительно покоя
	local bodyMove = B0 * joints.Body.Transform * B0:Inverse()
	if name == "Body" then
		return bodyMove, bodyMove
	end
	local up, upJoint = bodyMove, bodyMove
	if joints[name].Part0 ~= body then
		up, upJoint = moved(joints[name].Part0.Name)
	end
	return up * rest[name] * bones[name].Transform * rest[name]:Inverse(),
		upJoint * pivot[name] * joints[name].Transform * pivot[name]:Inverse()
end

local function frame(label)
	local out = {}
	for name in pairs(joints) do
		local byBone, byJoint = moved(name)
		for _, p in ipairs({ Vector3.new(0, 0, 0), Vector3.new(1, 2, 3) }) do
			local w = B0 * p
			near(byBone * w, byJoint * w, "кость " .. name .. " (" .. label .. ")")
		end
		local rel = B0:Inverse() * byBone * B0
		local p, r = rel.Position, rel.r
		table.insert(out, string.format("%s %.4f %.4f %.4f " .. string.rep("%.5f ", 9), name, p.X / s, p.Y / s, p.Z / s,
			r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9]))
	end
	print(label .. "|" .. table.concat(out, ";"))
end

local function run(t)
	for _ = 1, math.floor(t * 30 + 0.5) do
		__NOW += 1 / 30
		RunService.PreSimulation:__fire(1 / 30)
	end
end
local ATTRS = { "Move", "WindupAt", "WindupLen", "StrikeAt", "ExposedUntil", "StunUntil", "DashUntil", "HurtAt" }
local function clear()
	for _, a in ipairs(ATTRS) do
		model:SetAttribute(a, nil)
	end
	run(0.6)
end
local function attack(move, label)
	model:SetAttribute("Move", move)
	model:SetAttribute("WindupAt", __NOW)
	model:SetAttribute("WindupLen", 1)
	run(0.95)
	frame(label .. ": windup")
	model:SetAttribute("WindupAt", nil)
	if move == "charge" then
		model:SetAttribute("DashUntil", __NOW + 0.45)
		run(0.3)
	else
		model:SetAttribute("StrikeAt", __NOW)
		run(0.16)
	end
	frame(label .. ": strike")
	clear()
end

run(0.5)
frame("idle")
-- шаг: корень едет вперёд, поза считается по скорости
for i = 1, 2 do
	for _ = 1, 8 * i + 4 do
		model.HumanoidRootPart.CFrame += Vector3.new(0, 0, -spec.speed / 30)
		run(1 / 30)
	end
	frame("walk " .. i)
end
run(1)
if KIND == "Golem" then
	attack("slam", "slam")
	attack("throw", "throw")
	model:SetAttribute("ExposedUntil", __NOW + 1)
	run(0.8)
	frame("exposed")
elseif KIND == "Troll" then
	attack("melee", "club")
	attack("sweep", "sweep")
	attack("roar", "roar")
elseif KIND == "Boar" then
	attack("charge", "charge")
else
	attack("melee", "bite")
end
clear()
model:SetAttribute("StunUntil", __NOW + 1)
run(0.5)
frame("stun")
clear()
model:SetAttribute("DieAt", __NOW)
run(0.3)
frame("death 1")
run(0.4)
frame("death 2")

-- нагрузка: за спиной камеры и дальше CreepView суставы стоят, вдали обновляются реже
local function updates(cf) -- сколько раз за секунду (60 кадров) изменилась поза
	camera(cf)
	local n, last = 0, joints.Head.Transform
	for _ = 1, 60 do
		__NOW += 1 / 60
		RunService.PreSimulation:__fire(1 / 60)
		if joints.Head.Transform ~= last then
			n += 1
			last = joints.Head.Transform
		end
	end
	return n
end
model:SetAttribute("DieAt", nil)
local at = model.HumanoidRootPart.Position -- в заглушке при ходьбе едет только корень
local function count(cf, lo, hi, what)
	local n = updates(cf)
	assert(n >= lo and n <= hi, what .. ": обновлений за секунду " .. n)
end
count(CFrame.new(at + Vector3.new(0, 0, 20)), 58, 60, "рядом")
count(CFrame.new(at + Vector3.new(0, 0, 90)), 11, 16, "средняя даль")
count(CFrame.new(at + Vector3.new(0, 0, 150)), 6, 9, "дальний край")
count(CFrame.new(at + Vector3.new(0, 0, 170)), 0, 0, "слишком далеко")
count(CFrame.new(at + Vector3.new(0, 0, -40)), 0, 0, "за спиной камеры")
count(CFrame.new(at + Vector3.new(90, 0, 40)), 0, 0, "сбоку за краем экрана")
count(CFrame.new(at + Vector3.new(0, 0, 20)), 58, 60, "снова рядом")
