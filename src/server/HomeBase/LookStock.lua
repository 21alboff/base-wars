-- ModuleScript "LookStock" -> ServerScriptService.Server.HomeBase
-- Модели дополнительных обликов зданий (Look_*): другие дома и предметы других интерьеров. Нужны только в своём замке,
-- поэтому грузятся, когда на сервере построен первый замок этой расы, а не вместе с миром. Копии в натуральную
-- величину, подошва в нуле, лицом в -Z, лежат в ReplicatedStorage.LookModels: рисует их клиент (LookDraw).
-- Pieces — сколько в модели частей: по нему клиент видит, что она доехала целиком.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Looks = require(Shared:WaitForChild("BuildingLooks"))
local Rooms = require(Shared:WaitForChild("LookRooms"))
local Server = script.Parent and script.Parent.Parent
local HDModels = require(Server:WaitForChild("Visuals"):WaitForChild("HDModels"))

local LookStock = {}

local opened = {}

-- Имя модели -> её высота в стадах
function LookStock.list(race)
	local out = {}
	for _, name in ipairs(Rooms.models(race)) do
		out[name] = Rooms.Size[name][2]
	end
	for _, b in ipairs(Looks.Buildings[race] or {}) do
		local extra = Looks.Extra[Looks.id("facade", race, b.id)]
		if extra then
			out["Look_House_" .. race .. "_" .. b.id] = extra.size[2]
			for name, size in pairs(extra.parts or {}) do
				out[name] = size[2]
			end
		end
	end
	return out
end

local function publish(folder, name, height)
	if folder:FindFirstChild(name) then
		return
	end
	for _, pause in ipairs({ 0, 30, 60, 120, 240 }) do -- сбой загрузки: без повтора облик не появился бы до конца сервера
		task.wait(pause)
		if HDModels.fetch(name) then
			break
		end
	end
	if folder:FindFirstChild(name) then
		return
	end
	local m = HDModels.actor(name, CFrame.new(), { height = height })
	if not m then
		return
	end
	m.Name = name
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			d.CastShadow = string.sub(name, 1, 11) == "Look_House_"
		end
	end
	m:SetAttribute("Pieces", #m:GetDescendants())
	m.Parent = folder
end

function LookStock.open(race)
	if opened[race] then
		return
	end
	opened[race] = true
	local folder = ReplicatedStorage:FindFirstChild("LookModels")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "LookModels"
		folder.Parent = ReplicatedStorage
	end
	for name, height in pairs(LookStock.list(race)) do
		task.spawn(publish, folder, name, height)
	end
end

return LookStock
