-- ModuleScript "ViewBlock" -> Visuals
-- Постройки, которые могут закрыть бой: мельницы, палатки, руины, камни лагерей. Помечает папку или модель и пишет
-- её габарит, а клиент (Canopy.client.lua) делает её прозрачной, когда она стоит между камерой и героем.
local CanopyRules = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("CanopyRules"))

local ViewBlock = {}

local MIN_HEIGHT = 4 -- ниже этого предмет никого не закрывает

-- Папка для одной постройки: в неё складывают детали, потом зовут mark
function ViewBlock.group(parent, name)
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

-- Коробка с центром center (CFrame) и размером size
function ViewBlock.box(root, center, size)
	root:SetAttribute("ViewCenter", center)
	root:SetAttribute("ViewSize", size)
	root:AddTag(CanopyRules.BLOCK_TAG)
end

-- Коробка по видимым деталям root в осях frame. Возвращает false, если постройка низкая
function ViewBlock.mark(root, frame)
	local lo, hi = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("BasePart") and d.Transparency < 1 then
			local cf, h = frame:ToObjectSpace(d.CFrame), d.Size / 2
			local x, y, z = cf.XVector * h.X, cf.YVector * h.Y, cf.ZVector * h.Z
			local half = Vector3.new(math.abs(x.X) + math.abs(y.X) + math.abs(z.X), math.abs(x.Y) + math.abs(y.Y) + math.abs(z.Y),
				math.abs(x.Z) + math.abs(y.Z) + math.abs(z.Z))
			lo, hi = lo:Min(cf.Position - half), hi:Max(cf.Position + half)
		end
	end
	if hi.Y - math.max(lo.Y, 0) < MIN_HEIGHT then
		return false
	end
	ViewBlock.box(root, frame * CFrame.new((lo + hi) / 2), hi - lo)
	return true
end

return ViewBlock
