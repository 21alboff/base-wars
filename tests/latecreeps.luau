-- Существо доехало до клиента по частям (отчёты dot 208 и 217): CreepLife обязан оживить деталь, когда бы она ни пришла.
-- Собирает и запускает tests/latecreeps.py: LOOK — какое существо проверяем.
local Config = require("Config")
local KIND = ({ Creep_Wolf = "Wolf", Creep_WolfLeader = "WolfLeader", Creep_Boar = "Boar", Creep_ForestGolem = "Golem", Creep_Troll = "Troll", Creep_Ogre = "Troll" })[LOOK]
if LOOK == "Creep_Troll" then -- прежний облик: в лагерях его сменил огр, тролль остался королём Арены
	Config.Creeps.Troll.look = nil
end
Config.Creeps.packs = { wolves = { { KIND, 0, 0 } } }
Config.Creeps.camps = { { kind = "wolves", level = 1, x = 150, z = -65 } }
task.delay = function() end
task.wait = function(t) -- ожидание в заглушке сдвигает часы, иначе цикл «жди деталь» не кончится
	__NOW += t or 1 / 30
end
local Creeps = require("Creeps")
Creeps.init({})
Creeps.spawnTrainingCamps()
getmetatable(workspace).Emit = function() end

local model
for _, m in ipairs(workspace:FindFirstChild("Creeps"):GetChildren()) do
	model = model or m:GetAttribute("Creep") and m or nil
end
local body = model:FindFirstChild("Body")
workspace.CurrentCamera = { CFrame = body.CFrame, FieldOfView = 70, ViewportSize = Vector2.new(1280, 720) }

-- снимаем с существа детали: они «ещё едут»
local giant = KIND == "Golem" or KIND == "Troll"
local LATE = giant and { "ArmR", "LegL", "Head" } or { "LegFL", "Head", "LegBR" }
if KIND == "Boar" then
	table.insert(LATE, "TuskL")
elseif KIND == "Golem" then
	table.insert(LATE, "EyeL")
end
local away = {}
for _, name in ipairs(LATE) do
	away[name] = assert(model:FindFirstChild(name), "у существа нет детали " .. name)
	away[name].Parent = nil
end
local bodyJoint = body:FindFirstChild("Body")
bodyJoint.Parent = nil

require("CreepLife")
local RunService = game:GetService("RunService")
local function play(seconds)
	for _ = 1, seconds * 30 do
		__NOW += 1 / 30
		model.HumanoidRootPart.CFrame *= CFrame.new(0, 0, -5 / 30) -- идёт: лапы и руки обязаны шагать
		workspace.CurrentCamera.CFrame = CFrame.new(model.HumanoidRootPart.Position)
		RunService.PreSimulation:__fire(1 / 30)
	end
end
local function arrive(d, parent)
	d.Parent = parent
	model.DescendantAdded:__fire(d)
	for _, x in ipairs(d:GetDescendants()) do
		model.DescendantAdded:__fire(x)
	end
end
local function moves(joint)
	local far = 0
	local rest = joint.Transform or CFrame.new()
	for _ = 1, 20 do
		play(0.1)
		local now = joint.Transform or CFrame.new()
		far = math.max(far, (now.LookVector - rest.LookVector).Magnitude + (now.Position - rest.Position).Magnitude)
	end
	return far
end

play(1)
assert(bodyJoint.Transform == nil or bodyJoint.Transform.Position.Magnitude == 0, "сустава тела ещё нет, а он уже движется")
play(12) -- дольше любого разумного ожидания
arrive(bodyJoint, body)
assert(moves(bodyJoint) > 1e-3, LOOK .. ": сустав тела приехал через 13 секунд и остался неподвижным")
for _, name in ipairs(LATE) do
	play(11)
	arrive(away[name], model)
	local joint = away[name]:FindFirstChild(name)
	if joint then
		assert(moves(joint) > 1e-3, LOOK .. ": деталь " .. name .. " приехала поздно и осталась неподвижной")
	end
end

-- подробная модель: одна кость отстала от остальных дольше, чем их ждёт findBones
local hd, late = Instance.new("Model"), nil
hd.Name = "HD"
for _, d in ipairs(model:GetDescendants()) do
	if d.ClassName == "Motor6D" and d.Name ~= "Body" then
		local b = Instance.new("Bone")
		b.Name, b.WorldCFrame, b.Transform = d.Name, d.Part0.CFrame * d.C0, CFrame.new()
		if d.Name == LATE[1] then
			late = b
		else
			b.Parent = hd
		end
	end
end
arrive(hd, model)
play(8)
arrive(late, hd)
assert(moves(late) > 1e-3, LOOK .. ": кость " .. late.Name .. " приехала поздно и осталась неподвижной")

-- поздняя деталь не повторяет уже показанный удар
local Show, shown = require("CreepShow"), 0
local strike = Show.strike
Show.strike = function(c)
	shown += 1
	return strike(c)
end
model:SetAttribute("Move", "melee")
model:SetAttribute("StrikeAt", __NOW)
play(0.1)
arrive(away[LATE[1]], model)
play(0.3)
assert(shown == 1, LOOK .. ": удар показан " .. shown .. " раз вместо одного")
print(LOOK .. ": поздние детали оживают")
