-- ModuleScript "HandGrip" -> ReplicatedStorage.Shared
-- Где у аватара ладонь. Высота детали RightHand у аватаров разная: у обычного тела 0,3 стада, у некоторых
-- покупных почти 2, и расчёт по нижнему краю детали уводил меч под пол. Поэтому берём точку хвата
-- RightGripAttachment, которую Roblox ставит в каждую руку, а край детали — только если точки нет.

local HandGrip = {}

local STAFF_BELOW = 2.1 -- столько посоха ниже кулака (Shared.WeaponShapes, Weapon_Staff)

-- Точка хвата в осях детали руки. Поворот точки не берём: у аватаров он разный, а оружие ставим сами.
function HandGrip.point(hand)
	local a = hand:FindFirstChild("RightGripAttachment")
	if a and a:IsA("Attachment") then
		return a.Position
	end
	return Vector3.new(0, -hand.Size.Y / 2 + 0.1, 0)
end

-- Высота ладони над полом, когда рука опущена: по точкам скелета, от корня до кисти. nil — скелет не R15
-- или ещё не собран. По положению руки в мире считать нельзя: она качается на бегу и поднята в ударе.
local CHAIN = {
	{ "HumanoidRootPart", "LowerTorso", "RootRigAttachment" },
	{ "LowerTorso", "UpperTorso", "WaistRigAttachment" },
	{ "UpperTorso", "RightUpperArm", "RightShoulderRigAttachment" },
	{ "RightUpperArm", "RightLowerArm", "RightElbowRigAttachment" },
	{ "RightLowerArm", "RightHand", "RightWristRigAttachment" },
}
function HandGrip.restHeight(character, hand)
	local hum = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not hum or not root then
		return nil
	end
	local y = hum.HipHeight + root.Size.Y / 2
	for _, link in ipairs(CHAIN) do
		local p0, p1 = character:FindFirstChild(link[1]), character:FindFirstChild(link[2])
		local a0 = p0 and p0:FindFirstChild(link[3])
		local a1 = p1 and p1:FindFirstChild(link[3])
		if not a0 or not a1 then
			return nil
		end
		y += a0.Position.Y - a1.Position.Y
	end
	return y + HandGrip.point(hand).Y
end

-- На сколько поднять посох в кулаке, чтобы у невысокого героя он не уходил нижним концом в землю
function HandGrip.staffLift(character, hand)
	local h = HandGrip.restHeight(character, hand)
	return h and math.clamp(STAFF_BELOW - h, 0, 2.1) or 0
end

return HandGrip
