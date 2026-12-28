-- Script "CollectionModels" -> ServerScriptService.Server
-- Объёмные предметы для окна «Инвентарь» и лавки гоблина в лобби (клиент: ItemStage). Модели из облака лежат в ServerStorage, игроки их не
-- видят, поэтому сюда, в ReplicatedStorage.CollectionModels, кладутся копии: нашивка, рамки, знамёна и бусты
-- (Reward_*, лепит tools/hdcloud/collection_blender.py), два облика меча и боец с парадным флажком.
-- У каждой модели подошва в нуле, лицом в -Z; Pieces — сколько в ней частей: по нему клиент видит, что она доехала.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Server = script.Parent
local Cosmetics = require(Server:WaitForChild("Cosmetics"))
local Visuals = require(Server:WaitForChild("Visuals"))
local HDModels = require(Server.Visuals:WaitForChild("HDModels"))
local ArenaHD = require(Server:WaitForChild("Trials"):WaitForChild("ArenaHD"))
local LobbyHD = require(Server.Visuals:WaitForChild("LobbyHD"))
local Kit = require(Server.Visuals:WaitForChild("Kit"))
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Races = require(Shared:WaitForChild("Races"))
local Looks = require(Shared:WaitForChild("BuildingLooks"))
local LookRooms = require(Shared:WaitForChild("LookRooms"))
local WeaponShapes = require(Shared:WaitForChild("WeaponShapes"))

local out = Instance.new("Folder")
out.Name = "CollectionModels"
out.Parent = ReplicatedStorage

local function publish(name, model)
	model.Name = name
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.CastShadow = false
		end
	end
	model:SetAttribute("Pieces", #model:GetDescendants())
	model.Parent = out
end

-- Рост как у моделей из генератора: по нему ItemStage ставит камеру
local HEIGHTS = { Reward_Badge = 3.141, Reward_FrameGuard = 1.74, Reward_FrameVeteran = 2.245, Reward_FrameConqueror = 3.106, Reward_Stone = 1.12, Reward_Elixir = 3.16, Reward_Power = 2.6,
	Reward_Seals_1 = 1.691, Reward_Seals_2 = 3.006, Reward_Seals_3 = 3.359 }
for _, race in ipairs(Races.Order) do
	HEIGHTS["Reward_Banner_" .. race] = Cosmetics.BANNER_HEIGHT
end

-- Меч лежит наискосок, середина в нуле. Рукоять и гарда — цвета облика, как их красит WeaponLook
local LEAN = CFrame.Angles(0, 0, math.rad(52)) * CFrame.new(0, -1.95, 0)
local BLADE = { Edge = Color3.fromRGB(214, 222, 234) }
local function sword(id)
	local style = Cosmetics.SwordStyles[id]
	local model = Instance.new("Model")
	for _, piece in ipairs({ "Guard", "Grip", "Edge", "Core" }) do
		local name = "Weapon_Longsword_" .. piece
		local m, parts = HDModels.fitExact(name, LEAN, WeaponShapes[name], 1)
		if not m then
			model:Destroy()
			return nil
		end
		local look = style[piece]
		for _, p in ipairs(parts) do
			if look then
				for _, skin in ipairs(p:GetChildren()) do
					if skin:IsA("SurfaceAppearance") then
						skin:Destroy()
					end
				end
				pcall(function()
					p.TextureID = ""
				end)
				p.Color, p.Material = look[1], Enum.Material.SmoothPlastic -- металл в окне предмета чёрный: отражать ему нечего
			elseif BLADE[piece] then
				p.Color, p.Material = BLADE[piece], Enum.Material.SmoothPlastic
			end
		end
		m.Parent = model
	end
	return model
end

local function parade()
	local race = Races.Default
	if not HDModels.find(race, "Spear") then
		return nil
	end
	local def = Config.Classes.Spear.size
	local size = { def[1], def[2], def[3] }
	local root, model = Visuals.buildUnit({ class = "Spear", rank = 1, look = 1, side = 1, lane = 2, size = size, race = race }, CFrame.new(0, size[2] / 2, 0), nil)
	if model then
		Cosmetics.paradePennant(model, root, size[2], size[3], Kit.Team[1])
	end
	return model
end

-- Товары лавки: манекен с Арены и уменьшенные постройки базы. Box — габарит, по нему ItemStage ставит камеру
local function dummy()
	local model = Instance.new("Model")
	for _, piece in ipairs({ "Dummy", "DummyTint", "DummyBoss" }) do
		if not ArenaHD.put(model, piece, CFrame.new()) then
			model:Destroy()
			return nil
		end
	end
	return model
end
local GOODS = { Work_Sawmill = 6, Work_Quarry = 6, Plaza_Treasure = 4, Midnight_Garrison = 8, Temple_Garrison = 8, Pirates_Garrison = 8 }

local MAKE = { Parade = parade, Dummy = dummy }
for name, height in pairs(GOODS) do
	MAKE[name] = function()
		LobbyHD.skin(ServerStorage.HDModels) -- картинку постройкам накладывает игра: без неё сетка белая
		local model = HDModels.actor(name, CFrame.new(), { height = height })
		if model then
			model:SetAttribute("Box", model:GetExtentsSize())
		end
		return model
	end
end
for name, height in pairs(HEIGHTS) do
	MAKE[name] = function()
		return HDModels.actor(name, CFrame.new(), { height = height })
	end
end
for id in pairs(Cosmetics.SwordStyles) do
	if id ~= "default" then
		MAKE["Sword_" .. id] = function()
			return sword(id)
		end
	end
end

-- Облики зданий своей базы на карточках лавки: дом целиком или главный предмет комнаты. Вместе с миром эти модели
-- не грузятся (их берёт LookStock, когда построен замок расы), поэтому каждую просим отдельно
local LOOK_HEIGHT = 8
local function lookPiece(look)
	local name = LookRooms.showpiece(look.part, look.race, look.building)
	local extra = Looks.Extra[look.id]
	if not HDModels.fetch(name) then
		return
	end
	local model = HDModels.actor(name, CFrame.new(), { height = LOOK_HEIGHT })
	if not model then
		return
	end
	model:SetAttribute("Box", model:GetExtentsSize())
	for partName, size in pairs(extra.parts or {}) do -- крылья мельницы: на карточке стоят на своём месте, не крутятся
		local k = LOOK_HEIGHT / extra.size[2]
		local at = Vector3.new(size.at[1] - extra.shift[1], size.at[2] - size[2] / 2, size.at[3] - extra.shift[2])
		local piece = HDModels.fetch(partName) and HDModels.actor(partName, CFrame.new(at * k), { height = size[2] * k })
		if piece then
			piece.Parent = model
		end
	end
	publish(name, model)
end

-- Модели из облака подъезжают по одной уже после старта: пробуем снова, пока не соберём все
if ServerStorage:WaitForChild("HDModels", 60) then
	for _, l in ipairs(Looks.list(Races.Order)) do
		task.spawn(lookPiece, l)
	end
	for _ = 1, 60 do
		for name, make in pairs(MAKE) do
			local ok, model = pcall(make)
			if not ok then
				warn("Предмет инвентаря " .. name .. ": " .. tostring(model))
				MAKE[name] = nil
			elseif model then
				publish(name, model)
				MAKE[name] = nil
			end
		end
		if next(MAKE) == nil then
			break
		end
		task.wait(3)
	end
end
