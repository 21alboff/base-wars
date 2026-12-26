-- ModuleScript "LobbyFolk" -> ServerScriptService.Server.Visuals
-- Раздаёт клиентам модели жителей площади, кошки, собаки и белья: HD-модели лежат в ServerStorage, клиент их не видит.
-- Копии с картинкой лежат в ReplicatedStorage.FolkModels, у каждой точка поворота (WorldPivot) — в нуле осей модели.
-- Кто кого играет — Shared.LobbyFolkRules, оживляет LobbyFolk.client.lua.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local HDModels = require(script.Parent:WaitForChild("HDModels"))
local LobbyHD = require(script.Parent:WaitForChild("LobbyHD"))
local Rules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("LobbyFolkRules"))

local LobbyFolk = {}

function LobbyFolk.share()
	local folder = ServerStorage:FindFirstChild("HDModels")
	if not folder or ReplicatedStorage:FindFirstChild("FolkModels") then
		return nil
	end
	local want = {} -- [имя модели] = рост
	for _, role in pairs(Rules.Cast) do
		for _, name in ipairs(role.models) do
			want[name] = role.height
		end
	end
	for name, shape in pairs(Rules.Shapes) do
		want[name] = want[name] or shape.size[2]
	end
	local out = Instance.new("Folder")
	out.Name = "FolkModels"
	out.Parent = ReplicatedStorage
	local function add(name)
		local height = want[name]
		if not height or out:FindFirstChild(name) or not folder:FindFirstChild(name) then
			return
		end
		LobbyHD.skin(folder)
		local m
		if Rules.Shapes[name] then
			m = HDModels.fitExact(name, CFrame.new(), Rules.Shapes[name], 1)
		else
			m = HDModels.fitNamed(name, CFrame.new(), { height, height, height }, nil)
		end
		if m then
			m.Name = name
			m.PrimaryPart = nil
			m.WorldPivot = CFrame.new()
			local pieces = 0 -- сетки и кости приходят на клиент по одной: он сверяет, все ли на месте
			for _, d in ipairs(m:GetDescendants()) do
				pieces += (d:IsA("BasePart") or d:IsA("Bone")) and 1 or 0
			end
			m:SetAttribute("Pieces", pieces)
			m.Parent = out
		end
	end
	folder.ChildAdded:Connect(function(child) -- модель доехала позже остальных
		task.defer(add, child.Name)
	end)
	for name in pairs(want) do
		add(name)
	end
	return out
end

return LobbyFolk
