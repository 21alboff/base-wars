-- ModuleScript "ArenaWeapons" -> ReplicatedStorage.Shared
-- Модели десяти оружий арены: в руке, на стойке, на прилавке огра и в окне оружейной.
-- Сетки лепит tools/arena/weapons.py (без Meshy и кредитов), номера лежат в HDAssets (Arena_Arms_1..10), общая картинка —
-- ArenaArmsSkin. Клиент ServerStorage не видит, поэтому сервер (WeaponModels) кладёт образцы в ReplicatedStorage.ArenaArms.
-- Пока образца нет, оружие собирается из двух простых деталей.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shapes = require(script.Parent:WaitForChild("ArenaArmsShapes"))
local Rules = require(script.Parent:WaitForChild("TrialRules"))

local ArenaWeapons = {}

ArenaWeapons.GRIP = 0.8 -- высота кулака от низа рукояти

-- значки для окна оружейной: одна картинка, 5 × 2 клетки по порядку уровней (weapons.py icons)
ArenaWeapons.ICONS = "rbxassetid://127956470825665"
ArenaWeapons.ICON_CELL = 204

local function meshName(level)
	return "Arena_Arms_" .. level
end

-- Сервер: положить образец из загруженной модели. mesh — деталь-сетка, yaw — её поворот в файле, skin — SurfaceAppearance
function ArenaWeapons.publish(level, mesh, yaw, skin)
	local shape = Shapes[meshName(level)]
	local folder = ReplicatedStorage:FindFirstChild("ArenaArms")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "ArenaArms"
		folder.Parent = ReplicatedStorage
	end
	if not shape or folder:FindFirstChild(meshName(level)) then
		return
	end
	local p = mesh:Clone()
	p:ClearAllChildren()
	p.Name = meshName(level)
	p.Anchored = true
	p.Massless = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Material = Enum.Material.SmoothPlastic
	p.Size = Vector3.new(table.unpack(shape.size))
	-- нуль — низ рукояти, ось +Y, лицо в -Z
	p.CFrame = CFrame.new(table.unpack(shape.center)) * CFrame.Angles(0, math.rad(yaw), 0) * mesh.CFrame.Rotation
	if skin then
		skin:Clone().Parent = p
		p.Color = Color3.fromRGB(120, 108, 98) -- виден, пока не приехала картинка
	end
	p.Parent = folder
end

local function sample(level)
	local folder = ReplicatedStorage:FindFirstChild("ArenaArms")
	return folder and folder:FindFirstChild(meshName(level))
end

-- Приехала ли подробная модель
function ArenaWeapons.ready(level)
	return sample(level) ~= nil
end

local SIMPLE = { -- { древко, навершие }: размеры в стадах
	club = { Vector3.new(0.45, 4.8, 0.45), Vector3.new(0.8, 0.9, 0.8) },
	blade = { Vector3.new(0.7, 4.8, 0.18), Vector3.new(0.45, 0.6, 0.18) },
	hammer = { Vector3.new(0.35, 4.6, 0.35), Vector3.new(2, 1.2, 1.2) },
}
local function simple(parent, level, cf, scale, color)
	local look = Rules.Weapons[level]
	local size = SIMPLE[look.shape]
	local tone = color or Color3.fromRGB(table.unpack(look.color))
	local out = {}
	for i, y in ipairs({ size[1].Y / 2, 4.6 }) do
		local p = Instance.new("Part")
		p.Name = "Weapon"
		p.Size = size[i] * scale
		p.CFrame = cf * CFrame.new(0, y * scale, 0)
		p.Color = i == 1 and look.shape == "hammer" and not color and Color3.fromRGB(80, 56, 36) or tone
		p.Material = level == 1 and Enum.Material.Wood or look.shape == "hammer" and Enum.Material.Slate or Enum.Material.Metal
		p.Anchored = true
		p.Massless = true
		p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
		p.Parent = parent
		out[i] = p
	end
	return out[1]
end

-- Ставит оружие уровня level в рамку cf: низ рукояти в нуле, ось +Y, лицо в -Z. scale — размер (1 — около 5 стадов),
-- color — оттенок поверх картинки (тёмный для закрытых). Возвращает деталь; детали закреплены и ни с чем не сталкиваются.
function ArenaWeapons.place(parent, level, cf, scale, color)
	level = math.clamp(math.floor(level), 1, Rules.MaxWeapon)
	scale = scale or 1
	local from = sample(level)
	if not from then
		return simple(parent, level, cf, scale, color)
	end
	local p = from:Clone()
	p.Name = "Weapon"
	p.Size = from.Size * scale
	p.CFrame = cf * CFrame.new(from.Position * scale) * from.CFrame.Rotation
	if color then
		local skin = p:FindFirstChildOfClass("SurfaceAppearance")
		if skin then
			skin.Color = color
		end
		p.Color = color
	end
	p.Parent = parent
	return p
end

return ArenaWeapons
