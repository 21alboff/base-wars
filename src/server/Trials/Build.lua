-- ModuleScript "Build" -> ServerScriptService.Server.Trials
-- Кирпичики построек Арены: деталь, надпись, кнопка, факел, арка, оружие. Из них Hypogeum складывает подземелье,
-- а Arena — саму арену. Размеры построек — Shared.ArenaMap.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Rules = require(Shared:WaitForChild("TrialRules"))

local Build = {}

local rgb = Color3.fromRGB
local M = Enum.Material
Build.C = {
	stone = rgb(150, 128, 100), -- песчаник стен
	light = rgb(186, 162, 126), -- светлые камни: арки, карнизы
	dark = rgb(96, 80, 64),
	floor = rgb(134, 114, 90),
	black = rgb(30, 25, 22),
	iron = rgb(58, 56, 58),
	wood = rgb(104, 72, 46),
	darkWood = rgb(70, 48, 32),
	gold = rgb(228, 178, 84),
	red = rgb(146, 34, 30),
	cream = rgb(226, 208, 170),
	fire = rgb(255, 158, 66),
	sand = rgb(218, 184, 128),
	bronze = rgb(176, 124, 62),
}
local C = Build.C

function Build.part(parent, name, size, cf, color, material)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or M.Slate
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanTouch = false
	p.CastShadow = false -- теней от сотен камней почти не видно, а кадры они отнимают
	p.Parent = parent
	return p
end

function Build.deco(p)
	p.CanCollide = false
	p.CanQuery = false
	return p
end

-- Украшение, сквозь которое можно пройти
function Build.trim(...)
	return Build.deco(Build.part(...))
end

-- Невидимая преграда
function Build.block(parent, name, size, cf)
	local p = Build.part(parent, name, size, cf, C.stone)
	p.Transparency = 1
	p.CanQuery = false
	return p
end

-- Стоячий цилиндр: width — толщина, height — высота
function Build.round(parent, name, width, height, cf, color, material)
	local p = Build.trim(parent, name, Vector3.new(height, width, width), cf * CFrame.Angles(0, 0, math.rad(90)), color, material)
	p.Shape = Enum.PartType.Cylinder
	return p
end

function Build.ball(parent, name, size, cf, color, material)
	local p = Build.trim(parent, name, Vector3.one * size, cf, color, material)
	p.Shape = Enum.PartType.Ball
	return p
end

-- Надпись на грани детали
function Build.sign(p, face, text, size, color, density)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Sign"
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = density or 30
	gui.LightInfluence = 0
	gui.MaxDistance = 140
	gui.Parent = p
	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.BackgroundTransparency = 1
	label.AnchorPoint, label.Position = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.fromScale(0.88, 0.86) -- поля: буквы не касаются рамки
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextWrapped = true
	label.TextColor3 = color or rgb(255, 240, 210)
	label.TextStrokeTransparency = 0.4
	label.Text = text
	label.Parent = gui
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = size or 60
	limit.Parent = label
	return label
end

function Build.prompt(p, action, object, hold)
	local pp = Instance.new("ProximityPrompt")
	pp.ActionText = action
	pp.ObjectText = object or ""
	pp.HoldDuration = hold or 0
	pp.MaxActivationDistance = 10
	pp.RequiresLineOfSight = false
	pp.KeyboardKeyCode = Enum.KeyCode.E
	pp.Parent = p
	return pp
end

function Build.light(parent, color, range, brightness, keep)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Shadows = false
	l:SetAttribute("KeepInLite", keep or nil) -- на телефоне горят только эти
	l.Parent = parent
	return l
end

-- Факел на стене. cf — точка на стене на высоте скобы, −Z от стены в комнату. lit — со светом: true или "keep"
function Build.torch(parent, cf, lit)
	local at = cf * CFrame.new(0, 0, -0.9) * CFrame.Angles(math.rad(-18), 0, 0)
	Build.trim(parent, "TorchGrip", Vector3.new(0.4, 2.4, 0.4), at, C.darkWood, M.Wood)
	Build.trim(parent, "TorchCup", Vector3.new(0.9, 0.5, 0.9), at * CFrame.new(0, 1.2, 0), C.iron, M.Metal)
	local flame = Build.trim(parent, "Torch", Vector3.new(0.7, 1.3, 0.7), at * CFrame.new(0, 2, 0), C.fire, M.Neon)
	if lit then
		Build.light(flame, rgb(255, 170, 90), 24, 2, lit == "keep")
	end
	return flame
end

-- Арка в стене толщиной 2: проём width, полукруглый верх. cf — середина проёма на полу, height — высота прямой части.
-- Возвращает высоту верхней точки проёма.
function Build.vault(parent, cf, width, height, color, count)
	local r, n = width / 2, count or 7
	local thick = r * 0.45 + 0.4
	local len = (r + thick) * 2 * math.tan(math.pi / n / 2)
	for i = 1, n do
		local a = math.pi * (i - 0.5) / n
		Build.trim(parent, "Voussoir", Vector3.new(len, thick, i == (n + 1) / 2 and 3 or 2.6),
			cf * CFrame.new(math.cos(a) * (r + thick / 2), height + math.sin(a) * (r + thick / 2), 0) * CFrame.Angles(0, 0, a - math.pi / 2),
			color or C.light, M.Limestone)
	end
	return height + r
end

------------------------------------------------------------------
-- Оружие уровня level для стойки: { размер древка, размер навершия } по виду, ось +Y, рукоять в нуле
------------------------------------------------------------------
Build.SHAPES = {
	club = { Vector3.new(0.45, 3.6, 0.45), Vector3.new(0.8, 0.9, 0.8) },
	blade = { Vector3.new(0.75, 3.6, 0.18), Vector3.new(0.45, 0.6, 0.18) },
	hammer = { Vector3.new(0.35, 3.4, 0.35), Vector3.new(2, 1.2, 1.2) },
}
function Build.weapon(parent, cf, level, owned)
	local look = Rules.Weapons[level]
	local shape = Build.SHAPES[look.shape]
	local color = owned and rgb(look.color[1], look.color[2], look.color[3]) or rgb(44, 38, 34)
	local material = not owned and M.SmoothPlastic or level == 1 and M.Wood or look.shape == "hammer" and M.Slate or M.Metal
	local shaft = look.shape == "hammer" and (owned and C.wood or color) or color
	Build.trim(parent, "Weapon", shape[1] + Vector3.new(0, 1.2, 0), cf * CFrame.new(0, 1.8, 0), shaft, material)
	Build.trim(parent, "Weapon", shape[2], cf * CFrame.new(0, 4.3, 0), color, material)
end

-- Кнопка входа в Арену на завесе портала в лобби
function Build.lobbyPrompt(veil)
	return Build.prompt(veil, "Войти", "Арена гладиаторов")
end

return Build
