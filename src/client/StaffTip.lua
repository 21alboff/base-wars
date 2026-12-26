-- ModuleScript "StaffTip" -> StarterPlayerScripts.Client
-- Где сейчас кристалл посоха на экране. В приседе WeaponLook сдвигает посох вверх по кулаку, а серверный шар
-- остаётся на месте, поэтому заряд вылетал ниже кристалла. WeaponLook кладёт в модель оружия ссылку LookOrb
-- на показанный кристалл; пока её нет (герой далеко, модель не одета), берётся серверный шар.

local StaffTip = {}

local NAME = "LookOrb"

-- part — показанный кристалл или nil, если модель спрятана
function StaffTip.set(model, part)
	local link = model:FindFirstChild(NAME)
	if not link then
		if not part then
			return
		end
		link = Instance.new("ObjectValue")
		link.Name = NAME
		link.Parent = model
	end
	link.Value = part
end

-- Точка кристалла или nil, если посоха в руке нет
function StaffTip.of(character)
	local staff = character and character:FindFirstChild("HeroSword")
	local orb = staff and staff:FindFirstChild("Orb")
	if not orb then
		return nil
	end
	local link = staff:FindFirstChild(NAME)
	local shown = link and link.Value
	return (shown and shown.Parent and shown or orb).Position
end

return StaffTip
