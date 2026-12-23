-- ModuleScript "IntroRig" -> ReplicatedStorage.Shared
-- Позы действующих лиц заставки (король, антагонист, советник, солдаты и звери) по их скелету.
-- Поза — таблица «кость = как стоит»:
--   Vector3 — куда смотрит кость: LeftArm, LeftForeArm, LeftUpLeg, LeftLeg и правые (вдоль руки и ноги);
--   { x, y, z } — поворот в радианах вокруг осей модели поверх поворота родителя (корпус, голова, плащ).
-- Оси модели: вправо +X, вверх +Y, вперёд -Z. Кости, которых в позе нет, повторяют родителя.
-- Bone.Transform считается так же, как в BattleFX: поворот в осях модели переводится в оси кости.

local Rig = {}

local NEXT = { LeftArm = "LeftForeArm", LeftForeArm = "LeftHand", LeftUpLeg = "LeftLeg", LeftLeg = "LeftFoot",
	RightArm = "RightForeArm", RightForeArm = "RightHand", RightUpLeg = "RightLeg", RightLeg = "RightFoot" }

local ONE = CFrame.identity

-- поворот, который кратчайшим путём переводит направление a в b
local function between(a, b)
	local dot, axis = a:Dot(b), a:Cross(b)
	if axis.Magnitude < 1e-5 then
		if dot > 0 then
			return ONE
		end
		axis = math.abs(a.X) < 0.9 and a:Cross(Vector3.new(1, 0, 0)) or a:Cross(Vector3.new(0, 0, 1))
	end
	return CFrame.fromAxisAngle(axis.Unit, math.acos(math.clamp(dot, -1, 1)))
end

-- Скелет модели в покое. nil — костей нет (модель не загрузилась, вместо неё фигурка из деталей).
function Rig.new(model)
	local bones, order = {}, {}
	local pivot = model:GetPivot()
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Bone") and not bones[d.Name] then
			local rel = pivot:ToObjectSpace(d.WorldCFrame) -- WorldCFrame не считает Transform: это покой
			bones[d.Name] = { bone = d, name = d.Name, rest = rel.Rotation, inv = rel.Rotation:Inverse(), pos = rel.Position }
		end
	end
	if next(bones) == nil then
		return nil
	end
	local function add(b)
		if b.listed then
			return
		end
		b.listed = true
		local parent = b.bone.Parent
		b.parent = parent and parent:IsA("Bone") and bones[parent.Name] or nil
		if b.parent then
			add(b.parent)
		end
		table.insert(order, b)
	end
	for _, b in pairs(bones) do
		add(b)
	end
	for name, kid in pairs(NEXT) do
		if bones[name] and bones[kid] then
			bones[name].dir = (bones[kid].pos - bones[name].pos).Unit
		end
	end
	return { bones = bones, order = order }
end

-- Ставит позу. apply = false — только посчитать, где окажутся кости (b.at — место, b.turn — поворот в осях модели).
function Rig.solve(rig, pose, apply)
	for _, b in ipairs(rig.order) do
		local up = b.parent and b.parent.turn or ONE
		local want = pose[b.name]
		local turn = up
		if typeof(want) == "Vector3" then
			if b.dir and want.Magnitude > 1e-3 then
				turn = between(up:VectorToWorldSpace(b.dir), want.Unit) * up
			end
		elseif want then
			turn = CFrame.Angles(want[1], want[2], want[3]) * up
		end
		b.turn = turn
		b.at = b.parent and b.parent.at + up:VectorToWorldSpace(b.pos - b.parent.pos) or b.pos
		if apply ~= false then
			b.bone.Transform = b.inv * (up:Inverse() * turn) * b.rest
		end
	end
end

-- Рука side ("Left" / "Right") тянется кистью в точку target (в осях модели): дописывает в позу плечо и предплечье.
-- hint — куда смотрит локоть.
function Rig.reach(rig, pose, side, target, hint)
	local arm, fore, hand = rig.bones[side .. "Arm"], rig.bones[side .. "ForeArm"], rig.bones[side .. "Hand"]
	if not (arm and fore and hand) then
		return
	end
	Rig.solve(rig, pose, false)
	local a, b = (fore.pos - arm.pos).Magnitude, (hand.pos - fore.pos).Magnitude
	local to = target - arm.at
	local d = math.clamp(to.Magnitude, math.abs(a - b) + 0.01, a + b - 0.01)
	local dir = to.Magnitude > 1e-3 and to.Unit or Vector3.new(0, -1, 0)
	local along = (a * a - b * b + d * d) / (2 * d)
	local out = hint - dir * hint:Dot(dir)
	out = out.Magnitude > 1e-3 and out.Unit or Vector3.new(0, -1, 0)
	local elbow = dir * along + out * math.sqrt(math.max(0, a * a - along * along))
	pose[side .. "Arm"] = elbow.Unit
	pose[side .. "ForeArm"] = (dir * d - elbow).Unit
end

-- Поза между a и b: k от 0 до 1. Кость, которой нет в одной из поз, берётся из другой (поворот — от нуля).
function Rig.mix(a, b, k)
	local out = {}
	local function put(name)
		if out[name] ~= nil then
			return
		end
		local x, y = a[name], b[name]
		if typeof(x or y) == "Vector3" then
			x, y = x or y, y or x
			local v = x.Unit:Lerp(y.Unit, k)
			out[name] = v.Magnitude > 0.05 and v or y
		else
			x, y = x or { 0, 0, 0 }, y or { 0, 0, 0 }
			out[name] = { x[1] + (y[1] - x[1]) * k, x[2] + (y[2] - x[2]) * k, x[3] + (y[3] - x[3]) * k }
		end
	end
	for name in pairs(a) do
		put(name)
	end
	for name in pairs(b) do
		put(name)
	end
	return out
end

-- Поза по ключам { {секунда, поза}, ... } в миг t; между ключами — плавно
function Rig.track(keys, t)
	if t <= keys[1][1] then
		return Rig.mix(keys[1][2], {}, 0)
	end
	for i = 2, #keys do
		local a, b = keys[i - 1], keys[i]
		if t < b[1] then
			local k = (t - a[1]) / (b[1] - a[1])
			return Rig.mix(a[2], b[2], k * k * (3 - 2 * k))
		end
	end
	return Rig.mix(keys[#keys][2], {}, 0)
end

-- Ноги в шаге: phase — радианы шага, wide — размах (0.45 — шаг, 0.9 — бег)
function Rig.stride(pose, phase, wide)
	for i, side in ipairs({ "Left", "Right" }) do
		local p = phase + (i - 1) * math.pi
		local swing, lift = math.sin(p) * wide, math.max(0, math.cos(p)) * wide * 1.5
		local x = i == 1 and -0.05 or 0.05
		pose[side .. "UpLeg"] = Vector3.new(x, -1, -swing - lift * 0.25)
		pose[side .. "Leg"] = Vector3.new(x, -1, -swing + lift + (swing < 0 and -swing * 0.3 or 0))
	end
	return pose
end

return Rig
