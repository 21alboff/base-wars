-- ModuleScript "Puppet" -> StarterPlayerScripts.Client
-- Мирный боец на экране игрока: собрать суставы и кости модели и поставить ей позу. Позы считают те же модули,
-- что и в бою (UnitAnimator для суставов, UnitSkeleton для костей HD-бойцов). Кукольников двое:
-- жители своей базы (HomeResidents) и караул у ворот замка в лобби (LobbyLife).
--
-- st — запись бойца: model и root задаёт хозяин, остальное (joints, bones, parts, pose, skel) ведёт модуль.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Animator = require(Shared:WaitForChild("UnitAnimator"))
local Skeleton = require(Shared:WaitForChild("UnitSkeleton"))
local Grounding = require(Shared:WaitForChild("Grounding"))
local GroundRigs = require(Shared:WaitForChild("GroundRigs"))

local Puppet = {}

local baseC0 = setmetatable({}, { __mode = "k" })
local boneRest = setmetatable({}, { __mode = "k" })

function Puppet.collect(st)
	st.joints, st.bones, st.parts = {}, nil, {}
	st.pose, st.skel = st.pose or {}, st.skel or {}
	local root = st.root
	for _, d in ipairs(st.model:GetDescendants()) do
		if d:IsA("Weld") and string.sub(d.Name, 1, 2) == "J_" then
			if not baseC0[d] then
				baseC0[d] = d.C0
			end
			local name = string.sub(d.Name, 3)
			st.joints[name] = st.joints[name] or {}
			table.insert(st.joints[name], d)
		elseif d:IsA("Bone") then
			if not boneRest[d] then
				d.Transform = CFrame.identity
				local r = root.CFrame:ToObjectSpace(d.WorldCFrame).Rotation
				boneRest[d] = { r, r:Inverse() }
			end
			st.bones = st.bones or {}
			st.bones[d.Name] = d
		elseif d:IsA("BasePart") and d ~= root then
			table.insert(st.parts, d)
		end
	end
	st.ground = st.bones and Grounding.new(GroundRigs, st.model:GetAttribute("Kind"), st.model:GetAttribute("Look"), st.model:GetAttribute("Top"))
	st.dirty = false
end

local function applyJoints(st, pose)
	for name, list in pairs(st.joints) do
		local offset = pose[name]
		for _, weld in ipairs(list) do
			local base = baseC0[weld]
			if base then
				weld.C0 = offset and (base * offset) or base
			end
		end
	end
end

local function applyBones(st, pose)
	for name, bone in pairs(st.bones) do
		local r = pose[name]
		local rest = boneRest[bone]
		if r and rest then
			bone.Transform = rest[2] * CFrame.Angles(r[1], r[2], r[3]) * rest[1]
		elseif bone.Transform ~= CFrame.identity then
			bone.Transform = CFrame.identity
		end
	end
end

-- Поза по состоянию a (поля — в шапках UnitAnimator.pose и UnitSkeleton.pose)
function Puppet.pose(st, a)
	local pose = Animator.pose(a, st.pose)
	if st.bones then
		a.atkTime = Animator.AttackTime[a.cls]
		a.wounded = 0
		local skel = Skeleton.pose(a, st.skel)
		applyBones(st, skel)
		if st.ground and pose.Body then
			-- как в бою (BattleFX): лапы и туша не уходят под землю, флаг держится у спины
			Grounding.bend(st.ground, skel)
			pose.Body = Grounding.fix(st.ground, pose.Body, nil, 0,
				a.die and math.clamp(a.die / Animator.DeathTime, 0, 1) or nil)
			local flag = st.joints.Flag and baseC0[st.joints.Flag[1]]
			pose.Flag = flag and Grounding.flag(st.ground, flag) or nil
		end
	end
	applyJoints(st, pose)
end

return Puppet
