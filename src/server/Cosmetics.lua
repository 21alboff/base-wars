-- ModuleScript "Cosmetics" -> ServerScriptService.Server
-- Награды между матчами в мире: только вид, сила и читаемость боя не меняются.
--   * знамя расы — у алтаря своей стороны в бою и у входа на свою базу;
--   * облик меча — рукоять, гарда и навершие (цвет клинка по-прежнему показывает силу меча);
--   * нашивка и рамка — табличка над героем, над обычным именем Roblox;
--   * парадный облик — флажок цвета своей стороны на спине каждого бойца армии;
--   * жесты «Приветствие» и «Поклон» — сервер проверяет, открыт ли жест, и рассылает его всем (EmoteFX).
-- Что надето, хранит профиль (Shared.MatchRewards); игроку это выставляется атрибутами CosBadge, CosFrame,
-- CosSword, CosBanner, CosParade. Скрипт CosmeticsServer подключает всё это к игрокам.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Races = require(Shared:WaitForChild("Races"))
local MatchRewards = require(Shared:WaitForChild("MatchRewards"))

local HDModels = require(script.Parent:WaitForChild("Visuals"):WaitForChild("HDModels"))

local Cosmetics = {}

Cosmetics.BANNER_HEIGHT = 13.9 -- рост объёмного знамени (Reward_Banner_*), у знамени из деталей почти такой же

local GOLD = Color3.fromRGB(222, 178, 74)
local WOOD = Color3.fromRGB(78, 54, 34)

local function part(parent, name, size, cf, color, material, shape)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	if shape then
		p.Shape = shape
	end
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function raceColor(race)
	local c = Races.get(race).color or { 120, 120, 140 }
	return Color3.fromRGB(c[1], c[2], c[3])
end

------------------------------------------------------------------
-- Знамя
------------------------------------------------------------------
-- Знамя из простых деталей: пока модель из облака не загрузилась. Возвращает подставку
function Cosmetics.plainBanner(model, groundCF, race)
	local color = raceColor(race)
	local base = part(model, "Base", Vector3.new(1.8, 0.6, 1.8), groundCF * CFrame.new(0, 0.3, 0), Color3.fromRGB(110, 106, 100), Enum.Material.Slate)
	local poleH = 12
	part(model, "Pole", Vector3.new(poleH, 0.35, 0.35), groundCF * CFrame.new(0, 0.6 + poleH / 2, 0) * CFrame.Angles(0, 0, math.rad(90)),
		WOOD, Enum.Material.Wood, Enum.PartType.Cylinder)
	part(model, "Finial", Vector3.new(0.7, 0.7, 0.7), groundCF * CFrame.new(0, 0.6 + poleH + 0.3, 0), GOLD, Enum.Material.Metal, Enum.PartType.Ball)
	local barY = 0.6 + poleH - 0.6
	-- полотнище висит на перекладине поперёк взгляда (вдоль RightVector)
	part(model, "Bar", Vector3.new(3.4, 0.22, 0.22), groundCF * CFrame.new(0, barY, -0.25), GOLD, Enum.Material.Metal)
	local clothH, clothW = 5.6, 2.9
	local clothCF = groundCF * CFrame.new(0, barY - 0.15 - clothH / 2, -0.25)
	part(model, "Cloth", Vector3.new(clothW, clothH, 0.14), clothCF, color, Enum.Material.Fabric)
	part(model, "Trim", Vector3.new(clothW + 0.04, 0.4, 0.18), clothCF * CFrame.new(0, -clothH / 2 + 0.2, 0), GOLD, Enum.Material.Metal)
	-- знак: золотой ромб с тёмной серединой, с обеих сторон полотнища
	for _, z in ipairs({ -0.1, 0.1 }) do
		part(model, "Emblem", Vector3.new(1.3, 1.3, 0.06), clothCF * CFrame.new(0, 0.6, z) * CFrame.Angles(0, 0, math.rad(45)), GOLD, Enum.Material.Metal)
		part(model, "EmblemCore", Vector3.new(0.6, 0.6, 0.08), clothCF * CFrame.new(0, 0.6, z * 1.3) * CFrame.Angles(0, 0, math.rad(45)),
			color:Lerp(Color3.new(0, 0, 0), 0.35), Enum.Material.Fabric)
	end
	return base
end

-- groundCF: точка на земле, полотнище смотрит вдоль LookVector (туда, откуда на него смотрят)
function Cosmetics.buildBanner(parent, groundCF, race, ownerName)
	local model = Instance.new("Model")
	model.Name = "PersonalBanner"
	model:SetAttribute("Race", race)
	local hd = HDModels.actor("Reward_Banner_" .. race, groundCF, { height = Cosmetics.BANNER_HEIGHT })
	local base
	if hd then
		hd.Name = "Look"
		hd.Parent = model
		base = part(model, "Base", Vector3.new(1.8, 0.6, 1.8), groundCF * CFrame.new(0, 0.3, 0), WOOD) -- держит подпись и место модели
		base.Transparency = 1
	else
		base = Cosmetics.plainBanner(model, groundCF, race)
	end
	if ownerName then
		local gui = Instance.new("BillboardGui")
		gui.Size = UDim2.fromOffset(150, 22)
		gui.StudsOffset = Vector3.new(0, 1.2, 0)
		gui.MaxDistance = 70
		local text = Instance.new("TextLabel")
		text.Size = UDim2.fromScale(1, 1)
		text.BackgroundTransparency = 1
		text.Text = "Знамя " .. ownerName
		text.TextColor3 = GOLD
		text.TextStrokeTransparency = 0.3
		text.Font = Enum.Font.GothamBold
		text.TextScaled = true
		text.Parent = gui
		gui.Parent = base
	end
	model.PrimaryPart = base
	model.Parent = parent
	return model
end

local matchFolder = nil

-- Знамёна игроков матча у алтарей своих сторон. players = { [side] = Player или nil }
function Cosmetics.matchBanners(players)
	Cosmetics.clearMatch()
	matchFolder = Instance.new("Folder")
	matchFolder.Name = "MatchBanners"
	local altars = workspace:FindFirstChild("HeroAltars")
	for side = 1, 2 do
		local p = players[side]
		local race = p and p:GetAttribute("CosBanner")
		local altar = altars and altars:FindFirstChild("Altar" .. side)
		local base = altar and (altar.PrimaryPart or altar:FindFirstChild("Base"))
		if race and Races.isValid(race) and base then
			-- между алтарём и казной (казна в +Z от алтаря, гоблин в -Z), полотнище смотрит к воротам
			local facing = side == 1 and 1 or -1
			local at = Vector3.new(base.Position.X, base.Position.Y - base.Size.Y / 2, base.Position.Z + 8)
			pcall(Cosmetics.buildBanner, matchFolder, CFrame.lookAt(at, at + Vector3.new(facing, 0, 0)), race, p.DisplayName)
		end
	end
	matchFolder.Parent = workspace
end

function Cosmetics.clearMatch()
	if matchFolder then
		matchFolder:Destroy()
		matchFolder = nil
	end
end

-- Знамя у входа на свою базу. model — модель базы, origin — центр двора (вход в -Z).
function Cosmetics.homeBanner(model, origin, owner)
	local old = model:FindFirstChild("PersonalBanner")
	if old then
		old:Destroy()
	end
	local race = owner and owner:GetAttribute("CosBanner")
	if not race or not Races.isValid(race) then
		return
	end
	-- справа от дорожки от выхода к замку, полотнище смотрит на входящего
	local at = (origin * CFrame.new(8, 0, -40)).Position
	local toward = (origin * CFrame.new(8, 0, -60)).Position
	Cosmetics.buildBanner(model, CFrame.lookAt(at, toward), race, nil)
end

------------------------------------------------------------------
-- Меч: только рукоять
------------------------------------------------------------------
local SWORDS = {
	-- default: как собирает Heroes.giveSword
	default = {
		Grip = { Color3.fromRGB(92, 60, 36), Enum.Material.Wood },
		Guard = { Color3.fromRGB(150, 120, 60), Enum.Material.Metal },
		Pommel = { Color3.fromRGB(150, 120, 60), Enum.Material.Metal },
	},
	matte = {
		Grip = { Color3.fromRGB(32, 32, 36), Enum.Material.Fabric },
		Guard = { Color3.fromRGB(78, 84, 92), Enum.Material.Metal },
		Pommel = { Color3.fromRGB(78, 84, 92), Enum.Material.Metal },
	},
	engraved = {
		Grip = { Color3.fromRGB(110, 28, 30), Enum.Material.Fabric },
		Guard = { Color3.fromRGB(236, 190, 82), Enum.Material.Foil },
		Pommel = { Color3.fromRGB(236, 190, 82), Enum.Material.Foil },
	},
}
Cosmetics.SwordStyles = SWORDS

function Cosmetics.styleSword(sword, id)
	local style = SWORDS[id] or SWORDS.default
	for name, look in pairs(style) do
		local p = sword:FindFirstChild(name)
		if p and p:IsA("BasePart") then
			p.Color = look[1]
			p.Material = look[2]
		end
	end
end

function Cosmetics.refreshSword(player)
	local character = player.Character
	local sword = character and character:FindFirstChild("HeroSword")
	if sword then
		Cosmetics.styleSword(sword, player:GetAttribute("CosSword"))
	end
end

------------------------------------------------------------------
-- Нашивка и рамка над героем
------------------------------------------------------------------
local FRAMES = {
	guard = { color = Color3.fromRGB(130, 178, 228), back = Color3.fromRGB(26, 34, 48) },
	veteran = { color = GOLD, back = Color3.fromRGB(46, 32, 18) },
	-- нарисованная рамка (tools/hdcloud/collection_blender.py --tag): надпись встаёт в её окно
	conqueror = { color = Color3.fromRGB(120, 220, 255), back = Color3.fromRGB(40, 24, 78), image = "rbxassetid://92969733679676" },
}

-- Текст и рамка таблички по атрибутам (nil — таблички нет). Отдельно, чтобы проверять без Roblox.
function Cosmetics.tagLook(badge, frame)
	local title = badge and MatchRewards.BadgeTitles[badge] or nil
	local f = frame and FRAMES[frame] or nil
	if not title and not f then
		return nil
	end
	return {
		text = title or MatchRewards.FrameTitles[frame] or "",
		stroke = f and f.color or Color3.fromRGB(150, 150, 160),
		thickness = f and 2 or 1,
		back = f and f.back or Color3.fromRGB(28, 30, 38),
		image = f and f.image,
	}
end

function Cosmetics.refreshTag(player)
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	if not head then
		return
	end
	local old = head:FindFirstChild("HeroTag")
	if old then
		old:Destroy()
	end
	local look = Cosmetics.tagLook(player:GetAttribute("CosBadge"), player:GetAttribute("CosFrame"))
	if not look then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "HeroTag"
	gui.Size = UDim2.fromOffset(110, 22)
	gui.StudsOffset = Vector3.new(0, 3.6, 0) -- над именем Roblox
	gui.MaxDistance = 60
	gui.AlwaysOnTop = false
	local plate = Instance.new("TextLabel")
	plate.Size = UDim2.fromScale(1, 1)
	plate.BackgroundTransparency = 0.15
	if look.image then
		-- картинка 512×287, окно под надпись: середина на 0.612 высоты. Низ рамки там же, где низ обычной таблички
		gui.Size = UDim2.fromOffset(128, 72)
		gui.SizeOffset = Vector2.new(0, 0.5 - 11 / 72)
		local art = Instance.new("ImageLabel")
		art.Name = "Frame"
		art.Size = UDim2.fromScale(1, 1)
		art.BackgroundTransparency = 1
		art.Image = look.image
		art.Parent = gui
		plate.Size = UDim2.fromOffset(74, 20)
		plate.AnchorPoint = Vector2.new(0.5, 0.5)
		plate.Position = UDim2.fromScale(0.5, 0.612)
		plate.BackgroundTransparency = 1
		plate.ZIndex = 2
		-- рамка крупная: в матче и на Арене игрок свою не видит, чтобы она не закрывала бой, остальные видят всегда
		if player:GetAttribute("MatchSide") or player:GetAttribute("InTrials") then
			gui.PlayerToHideFrom = player
		end
	end
	plate.BackgroundColor3 = look.back
	plate.Text = look.text
	plate.TextColor3 = Color3.fromRGB(245, 236, 210)
	plate.Font = Enum.Font.GothamBold
	plate.TextScaled = true
	plate.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = plate
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = look.stroke
	stroke.Thickness = look.thickness
	stroke.Enabled = not look.image
	stroke.Parent = plate
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, look.image and 1 or 6)
	pad.PaddingRight = UDim.new(0, look.image and 1 or 6)
	pad.PaddingTop = UDim.new(0, 2)
	pad.PaddingBottom = UDim.new(0, 2)
	pad.Parent = plate
	gui.Parent = head
end

------------------------------------------------------------------
-- Парадный облик бойцов: флажок цвета стороны на спине (вызывает Visuals.buildUnit)
------------------------------------------------------------------
function Cosmetics.paradePennant(model, root, height, depth, teamColor)
	if not (model and root) then
		return
	end
	local s = math.clamp(height / 5, 0.6, 2.2)
	local top = root.CFrame * CFrame.new(0, height / 2, depth * 0.3) -- спина: перед модели смотрит в -Z
	local function welded(name, size, cf, color, material)
		local p = part(model, name, size, cf, color, material)
		p.Anchored = false
		p.Massless = true
		local w = Instance.new("WeldConstraint")
		w.Part0 = root
		w.Part1 = p
		w.Parent = p
		return p
	end
	welded("ParadePole", Vector3.new(0.12, 2.0, 0.12) * s, top * CFrame.new(0, 0.6 * s, 0), WOOD, Enum.Material.Wood)
	welded("ParadeFlag", Vector3.new(0.06, 0.8, 0.9) * s, top * CFrame.new(0, 1.15 * s, 0.45 * s), teamColor, Enum.Material.Fabric)
	welded("ParadeTip", Vector3.new(0.2, 0.2, 0.2) * s, top * CFrame.new(0, 1.65 * s, 0), GOLD, Enum.Material.Metal)
end

------------------------------------------------------------------
-- Атрибуты игрока из профиля
------------------------------------------------------------------
function Cosmetics.applyLook(player, data)
	local look = MatchRewards.worldLook(data)
	local changed = false
	for key, value in pairs({
		CosBadge = look.CosBadge or false,
		CosFrame = look.CosFrame or false,
		CosSword = look.CosSword or false,
		CosBanner = look.CosBanner or false,
		CosParade = look.CosParade or false,
	}) do
		local v = value ~= false and value or nil
		if player:GetAttribute(key) ~= v then
			player:SetAttribute(key, v)
			changed = true
		end
	end
	return changed
end

-- Жест: открыт ли он у игрока
function Cosmetics.canEmote(data, id)
	return type(id) == "string" and data ~= nil and data.unlocks.emotes ~= nil and data.unlocks.emotes[id] == true
end

return Cosmetics
