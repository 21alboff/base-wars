-- LocalScript "NightHero" -> StarterPlayer.StarterPlayerScripts.Client
-- Ночь на арене могильщика: бойцы видны сами. Слабый свет держится у каждого героя со стороны камеры и освещает его, а не арену;
-- провалился в яму — ещё и тонкий контур, иначе на телефоне герой сливается с землёй. В показе перед боем подсветки нет:
-- там светит только фонарь. Когда темно, решает TrialBoss (атрибут игрока ArenaDark = "show" или "fight").

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local COLOR = Color3.fromRGB(226, 232, 255)
local RANGE, BRIGHT = 9, 1.3
local PIT = 1.5 -- в яме ярче во столько раз
local BACK, UP = 3.5, 2.5 -- где свет: от груди к камере и вверх. Из середины тела он героя не осветил бы
local FADE = 0.6 -- секунд разгорается и гаснет
local NEAR = 120 -- бойцы своей арены

local kits, power = {}, 0 -- [персонаж] = { spot, light, line }

local function drop(character)
	local kit = kits[character]
	kits[character] = nil
	kit.spot:Destroy()
	if kit.line then
		kit.line:Destroy()
	end
end

local function kitOf(character, root)
	local kit = kits[character]
	if not kit then
		kit = { spot = Instance.new("Attachment"), light = Instance.new("PointLight") }
		kit.spot.Name = "NightHero"
		kit.light.Color, kit.light.Range, kit.light.Brightness, kit.light.Shadows = COLOR, RANGE, 0, false
		kit.light:SetAttribute("KeepInLite", true) -- нужнее всего как раз на телефоне, где графика лёгкая
		kit.light.Parent = kit.spot
		kit.spot.Parent = root
		kits[character] = kit
	end
	return kit
end

local function outline(kit, character, on)
	if on and not kit.line then
		local line = Instance.new("Highlight")
		line.Name = "NightHeroLine"
		line.FillTransparency, line.OutlineTransparency, line.OutlineColor = 1, 0.35, COLOR
		line.DepthMode = Enum.HighlightDepthMode.Occluded
		line.Adornee = character
		line.Parent = character
		kit.line = line
	elseif not on and kit.line then
		kit.line:Destroy()
		kit.line = nil
	end
end

RunService.RenderStepped:Connect(function(dt)
	local fight = player:GetAttribute("ArenaDark") == "fight"
	power = math.clamp(power + (fight and dt or -dt) / FADE, 0, 1)
	if power == 0 then
		for character in pairs(kits) do
			drop(character)
		end
		return
	end
	local camera, srv, seen = workspace.CurrentCamera, workspace:GetServerTimeNow(), {}
	local eye = camera.CFrame.Position
	for _, p in ipairs(Players:GetPlayers()) do
		local character = p.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and (p == player or p:GetAttribute("InTrials") and (root.Position - eye).Magnitude < NEAR) then
			seen[character] = true
			local kit = kitOf(character, root)
			local to = eye - root.Position
			to = Vector3.new(to.X, 0, to.Z)
			kit.spot.WorldPosition = root.Position + (to.Magnitude > 0.1 and to.Unit * BACK or Vector3.zero) + Vector3.new(0, UP, 0)
			local sunk = srv < (p:GetAttribute("PitUntil") or 0)
			kit.light.Brightness = BRIGHT * power * (sunk and PIT or 1)
			outline(kit, character, sunk and fight)
		end
	end
	for character in pairs(kits) do
		if not seen[character] then
			drop(character)
		end
	end
end)
