-- Существа лагерей с надетой моделью: настоящие Heroes/Creeps и CreepLife на заглушке Roblox, без Studio.
-- Собирает и запускает tests/preview/creeps.py (сам по себе файл не работает: нужны shim.luau и модули).
-- Проверяет, что модель встала ровно на каркас из деталей и что каждая кость двигается так же, как сустав,
-- при любом повороте костей в покое. Печатает кадры: «подпись|кость px py pz r00..r22;...».
local Shapes = require("CreepShapes")
local HDModels = require("HDModels")
local Config = require("Config")

local KIND = ({ Creep_Wolf = "Wolf", Creep_WolfLeader = "WolfLeader", Creep_Boar = "Boar", Creep_ForestGolem = "Golem", Creep_Troll = "Troll" })[LOOK]
local spec = Config.Creeps[KIND]
if KIND == "Troll" then
	spec.look = nil -- в лагерях его сменил огр (tests/ogre.py), тролль остался королём Арены
end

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

-- у зверей ещё спина, колени, стопы и пасть: старшая кость и точка сгиба — из BeastPose, creeps.py сверяет их с моделью
local above = {}
if KIND ~= "Troll" then -- у лагерного голема поясница, локти и колени: точки из GiantPose
	local sk = KIND == "Golem" and require("GiantPose").skeleton("forest") or require("BeastPose").skeleton(KIND == "Boar")
	above = sk.up
	for name, at in pairs(sk.at) do
		if not bones[name] then
			local b = Instance.new("Bone")
			b.Name = name
			rest[name] = body.CFrame * CFrame.new(at * s) * CFrame.Angles(rng:NextNumber(-3, 3), rng:NextNumber(-1, 1), rng:NextNumber(-3, 3))
			b.WorldCFrame = rest[name]
			b.Parent = part
			bones[name] = b
		else -- кость стоит по анатомии, сустав каркаса рядом: движение у них общее
			rest[name] = body.CFrame * CFrame.new(at * s) * rest[name].Rotation
			bones[name].WorldCFrame = rest[name]
		end
		print(string.format("SKEL %s %s %.3f %.3f %.3f", name, sk.up[name], at.X, at.Y, at.Z))
	end
end

getmetatable(workspace).Emit = function() end -- частиц заглушка не рисует
require("CreepLife")
local RunService = game:GetService("RunService")
local function camera(cf)
	workspace.CurrentCamera = { CFrame = cf, FieldOfView = 70, ViewportSize = Vector2.new(1280, 720) }
end
camera(CFrame.new(body.Position))

local B0 = body.CFrame
local function moved(name) -- движение кости в мире относительно покоя, по старшим костям
	if name == "Body" then
		return B0 * joints.Body.Transform * B0:Inverse()
	end
	local up = moved(above[name] or joints[name] and joints[name].Part0 ~= body and joints[name].Part0.Name or "Body")
	return up * rest[name] * bones[name].Transform * rest[name]:Inverse()
end
local function byParts(name) -- то же по суставам деталей
	if name == "Body" then
		return moved(name)
	end
	return byParts(joints[name].Part0 == body and "Body" or joints[name].Part0.Name) * pivot[name] * joints[name].Transform * pivot[name]:Inverse()
end

local ground -- земля в осях корня: высота в центре, подъём по x и по z
local function frame(label)
	if ground then
		label ..= string.format("@%.4f %.4f %.4f", ground[1] / s, ground[2], ground[3])
	end
	local out = {}
	local names = { Body = true }
	for name in pairs(bones) do
		names[name] = true
	end
	for name in pairs(names) do
		local byBone = moved(name)
		local byJoint = joints[name] and byParts(name) or byBone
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
	do -- валун до самого броска лежит в правом кулаке
		local Show, hold = require("CreepShow"), nil
		local windup = Show.windup
		local aim = Vector3.new(7, 1, -11)
		Show.windup = function(c)
			hold = c.hold
			assert(c.at() == nil, "валун взял чужой круг")
			model:SetAttribute("ThrowAt", aim) -- круг пришёл позже замаха
			assert(c.at() == aim, "валун летит не в круг этого голема")
			return windup(c)
		end
		model:SetAttribute("Move", "throw")
		model:SetAttribute("WindupLen", 1.3)
		model:SetAttribute("WindupAt", __NOW)
		for i = 1, 9 do
			run(0.1)
			local fist = moved("HandR") * (B0 * Vector3.new(4.06, -4.4, 0)) -- низ кулака
			local ball = B0 * model.HumanoidRootPart.CFrame:ToObjectSpace(CFrame.new(hold())).Position
			assert((ball - fist).Magnitude < 1.8, "валун не в руке: " .. (ball - fist).Magnitude .. " в " .. i / 10 .. " с")
			assert(i < 5 or ball.Y - B0.Position.Y > 6, "валун не над головой")
		end
		Show.windup = windup
		clear()
	end
	attack("throw", "throw")
	model:SetAttribute("ExposedUntil", __NOW + 1)
	run(0.8)
	frame("exposed")
	-- герой подошёл, когда голем уже устал: самого удара клиент не видел (Studio, b6f8a7a)
	for _, ago in ipairs({ 1.5, false }) do
		local note = { Move = "slam", ExposedUntil = __NOW + 1.5, StrikeAt = ago and __NOW - ago or nil }
		local st = { seed = 1, look = 0, phase = 0, gait = { go = 0, v = Vector3.new(0, 0, 0), foot = { { y = 0 }, { y = 0 } } }, model = {
			GetAttribute = function(_, name)
				return note[name]
			end,
		} }
		for i = 1, 40 do
			require("ForestPose").pose(st, __NOW + i / 30, __NOW + i / 30, 1 / 30)
			for _, v in ipairs(st.row) do
				assert(v == v and math.abs(v) < 100, "поза уставшего голема сломана")
			end
			assert(i ~= 25 or st.row[2] < -0.8, "голем раскрыт, а стоит как ни в чём не бывало")
		end
	end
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

-- посадка: склон вперёд, назад и вбок, поза стоя и самые низкие позы. Насколько ступни модели ушли в землю, считает creeps.py
local root = model.HumanoidRootPart
local stand = model:FindFirstChildOfClass("Humanoid").HipHeight + root.Size.Y / 2
local base = root.CFrame
local rays = 0
rawset(workspace, "Raycast", function(_, from, dir)
	rays += 1
	if not ground then
		return nil
	end
	local p = base:PointToObjectSpace(from)
	local y = base.Position.Y + ground[1] + ground[2] * p.X + ground[3] * p.Z
	if from.Y >= y and from.Y + dir.Y <= y then
		return { Position = Vector3.new(from.X, y, from.Z) }
	end
	return nil
end)
camera(CFrame.new(root.Position + Vector3.new(0, 0, 20)))
for _, g in ipairs({ { "flat", 0, 0, 0 }, { "uphill", 0, 0, -0.35 }, { "downhill", 0, 0, 0.35 }, { "side", 0, 0.35, 0 }, { "sunk", 3, 0, 0 } }) do
	ground = { g[2] - stand, g[3], g[4] }
	clear()
	root.CFrame += Vector3.new(0, 0, -0.1) -- лучи пускаются, когда существо сдвинулось
	run(0.6)
	root.CFrame = base
	run(0.6)
	frame("ground " .. g[1])
	if KIND == "Golem" then
		attack("slam", "ground slam " .. g[1])
		model:SetAttribute("ExposedUntil", __NOW + 1)
		run(0.8)
		frame("ground exposed " .. g[1])
	elseif KIND == "Troll" then
		attack("melee", "ground club " .. g[1])
	else
		attack(KIND == "Boar" and "charge" or "melee", "ground attack " .. g[1])
	end
	clear()
end
ground = nil

-- земля подъехала позже существа, а оно стоит: замер повторяется сам
do
	local function bodyY()
		return joints.Body.Transform.Position.Y
	end
	model:SetAttribute("ExposedUntil", nil)
	root.CFrame += Vector3.new(0, 0, -0.1)
	run(1)
	local before = bodyY()
	ground = { -stand + 1, 0, 0 }
	run(1.5)
	assert(bodyY() - before > 0.6, "стоящее существо не нашло подъехавшую землю: " .. bodyY() - before)
	-- вдали лучей меньше, чем вблизи
	local function moving(dist)
		camera(CFrame.new(root.Position + Vector3.new(0, 0, dist)))
		run(0.5)
		rays = 0
		for i = 1, 30 do
			root.CFrame += Vector3.new(0, 0, i % 2 == 0 and 0.2 or -0.2)
			run(1 / 30)
		end
		return rays
	end
	local near, far = moving(20), moving(90)
	assert(far > 0 and far * 3 < near, "лучей вблизи " .. near .. ", вдали " .. far)
	print("лучей в секунду на существо: вблизи " .. near .. ", вдали " .. far)
	camera(CFrame.new(root.Position + Vector3.new(0, 0, 20)))
	root.CFrame = base
	ground = nil
end

-- сервер: корень под землёй поднимается, стоящий на земле и подброшенный не трогаются
do
	ground = { -stand + 3, 0, 0 }
	for _, m in ipairs(workspace:FindFirstChild("Creeps"):GetChildren()) do
		if m:FindFirstChild("HumanoidRootPart") then
			m.HumanoidRootPart.AssemblyLinearVelocity = Vector3.new(0, -5, 0)
		end
	end
	for _ = 1, 40 do
		__NOW += 1 / 10
		RunService.Heartbeat:__fire(1 / 10)
	end
	local y = root.Position.Y - base.Position.Y
	assert(y > 2.9 and y < 3.3, "сервер не поднял существо из земли: " .. y)
	root.CFrame = base
	ground = { -stand - 4, 0, 0 }
	for _ = 1, 20 do
		__NOW += 1 / 10
		RunService.Heartbeat:__fire(1 / 10)
	end
	assert(math.abs(root.Position.Y - base.Position.Y) < 0.01, "сервер сдвинул существо в воздухе")
	ground = nil
end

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

-- гибель: великан и волк сначала падают, кабан сразу лопается; после хлопка модель спрятана
do
	local giant = KIND == "Golem" or KIND == "Troll"
	local wolf = not giant and KIND ~= "Boar"
	clear()
	model:SetAttribute("DieAt", __NOW)
	if giant or wolf then
		run(0.3)
		frame("death")
		if wolf then
			run(0.6)
			frame("dead")
		end
		assert(model.Body.LocalTransparencyModifier ~= 1, "существо лопнуло, не упав")
	end
	run(0.5)
	assert(model.Body.LocalTransparencyModifier == 1, "погибшее существо не лопнуло")
end

-- Полоска здоровья: своя, над макушкой модели; видна рядом и у раненого, прячется вдали и у погибшего
do
	local hum, root = model:FindFirstChildOfClass("Humanoid"), model:FindFirstChild("HumanoidRootPart")
	model:SetAttribute("DieAt", nil)
	hum.Health = hum.MaxHealth
	assert(hum.HealthDisplayType == Enum.HumanoidHealthDisplayType.AlwaysOff, "две полоски сразу")
	local top = (sh.center[2] + sh.size[2] / 2) * s
	assert(math.abs(model:GetAttribute("Top") - top) < 1e-3, "макушка не по модели")
	local me, gui, ch, hrp = Instance.new("Player"), Instance.new("Folder"), Instance.new("Model"), Instance.new("Part")
	gui.Name, gui.Parent = "PlayerGui", me
	hrp.Name, hrp.Parent = "HumanoidRootPart", ch
	me.Character = ch
	rawset(game:GetService("Players"), "LocalPlayer", me)
	local function bar()
		return gui:FindFirstChild("CreepBar")
	end
	local function stand(d)
		hrp.CFrame = CFrame.new(root.Position + Vector3.new(d, 0, 0))
	end
	local function fill()
		local best
		for _, f in ipairs(bar():GetDescendants()) do
			if f:IsA("Frame") and f.ZIndex == 4 then
				best = f
			end
		end
		return best
	end
	local steps = {
		{ function() stand(120) end, function() assert(bar() == nil, "полоска на другом конце карты") end },
		{ function() stand(20) end, function()
			assert(bar().Enabled and bar().AlwaysOnTop and bar().Adornee == root, "рядом нет полоски")
			assert(bar().StudsOffsetWorldSpace.Y > top, "полоска внутри модели")
			assert(fill().Size.X.Scale == 1, "у целого полоска не полная")
		end },
		{ function() stand(65) end, function() assert(not bar().Enabled, "целый вдали с полоской") end },
		{ function() hum.Health = hum.MaxHealth * 0.4 end, function()
			assert(bar().Enabled, "у раненого вдали нет полоски")
			assert(math.abs(fill().Size.X.Scale - 0.4) < 1e-3, "полоска не показывает урон")
		end },
		{ function() __COMPACT = true end, function() assert(bar().Size.X.Offset >= 60 and bar().Size.X.Offset <= 110, "размер на телефоне") end },
		-- вблизи макушка под верхней плашкой: имя и здоровье вожака строкой под ней, полоска над головой спрятана
		{ function() stand(8) __HEAD = Vector3.new(640, 90, 10) end, function()
			if not big then return end
			local row = gui:FindFirstChild("BossRow").Row
			assert(row.Visible and not bar().Enabled, "вожак под плашкой без строки")
			assert(row.BossName.Text == hum.DisplayName and string.find(row.BossHealth.Text, tostring(math.ceil(hum.MaxHealth))), "в строке нет имени или здоровья")
			assert(__SLOT ~= nil, "строка не заняла место")
		end },
		{ function() __HEAD = Vector3.new(640, 400, 10) end, function()
			if not big then return end
			assert(not gui:FindFirstChild("BossRow").Row.Visible and bar().Enabled and __SLOT == nil, "вожак виден, а строка осталась")
		end },
		{ function() __HEAD = Vector3.new(640, 400, -3) end, function()
			if not big then return end
			assert(gui:FindFirstChild("BossRow").Row.Visible, "вожак за спиной без строки")
		end },
		{ function() hum.Health = 0 end, function() assert(not bar().Enabled, "полоска у погибшего") end },
	}
	local big = model:GetAttribute("BigBar") == true
	__HEAD = Vector3.new(640, 400, 10)
	workspace.CurrentCamera = { ViewportSize = Vector2.new(1280, 720), WorldToViewportPoint = function() return __HEAD end }
	local i = 0
	local STOP = "стоп"
	task.wait = function()
		if i > 0 then
			steps[i][2]()
		end
		i += 1
		if not steps[i] then
			error(STOP, 0)
		end
		steps[i][1]()
	end
	local ok, err = pcall(function()
		require("CreepBars")
	end)
	assert(not ok and err == STOP, err)
	assert(i == #steps + 1, "полоска проверена не до конца")
end

-- Надписи лагерей: одна, у ближайшего лагеря, не дальше 60 от героя и не сквозь стены
do
	local folder = workspace:FindFirstChild("Creeps")
	for _, m in ipairs(folder:GetChildren()) do
		if m.Name == "CampMarker" then
			assert(m:FindFirstChildOfClass("BillboardGui").AlwaysOnTop == false, "надпись лагеря видна сквозь стены")
			m.Parent = nil
		end
	end
	local function marker(x)
		local m, gui = Instance.new("Part"), Instance.new("BillboardGui")
		m.Name, m.Position = "CampMarker", Vector3.new(x, 16, 0)
		gui.Enabled, gui.MaxDistance, gui.Parent = true, 80, m
		m.Parent = folder
		return gui
	end
	local a, b = marker(0), marker(40)
	local hrp = game:GetService("Players").LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
	local function at(x)
		return function() hrp.CFrame = CFrame.new(x, 0, 0) end
	end
	local steps = { -- { действие, видна ли A, видна ли B }
		{ at(-200), false, false },
		{ at(5), true, false },
		{ at(21), true, false }, -- чуть ближе к B: надпись не мигает на середине
		{ at(35), false, true },
		{ function() b.Enabled = false end, true, false }, -- зачищенный лагерь уступает соседу
		{ function() b.Enabled = true end, false, true },
		{ at(105), false, true }, -- запас на границе
		{ at(115), false, false },
	}
	local i = 0
	task.wait = function()
		if i > 0 then
			assert((a.MaxDistance > 1) == steps[i][2] and (b.MaxDistance > 1) == steps[i][3], "надписи лагерей, шаг " .. i)
		end
		i += 1
		if not steps[i] then
			error("стоп", 0)
		end
		steps[i][1]()
	end
	local ok, err = pcall(function()
		require("CampLabels")
	end)
	assert(not ok and err == "стоп", err)
	assert(i == #steps + 1, "надписи проверены не до конца")
end
