-- Script "HomeBaseServer" -> ServerScriptService.Server
-- Запускает свою базу игрока (вся логика в модуле Server.HomeBase) и ставит в лобби арку «Моя база»:
-- к северу от точки появления (z −22). К югу (z +22) стоит арка Коридора испытаний, её ставит Коридор.

local Server = script.Parent
local HomeBase = require(Server:WaitForChild("HomeBase"))
local Visuals = require(Server:WaitForChild("Visuals"))

local function buildLobbyArch()
	local spawn = workspace:WaitForChild("LobbySpawn")
	local x, z = spawn.Position.X, spawn.Position.Z - 22
	-- в замке-лобби пол ровный (атрибут FloorY), на старом месте у дороги — по рельефу
	local y = spawn:GetAttribute("FloorY") or Visuals.Geo.walkHeight(x, z)
	-- лицом к точке появления
	local cf = CFrame.lookAt(Vector3.new(x, y, z), Vector3.new(x, y, spawn.Position.Z))

	local model = Instance.new("Model")
	model.Name = "HomeBaseArch"
	local function part(size, offset, color, material)
		local p = Instance.new("Part")
		p.Anchored = true
		p.Size = size
		p.CFrame = cf * offset
		p.Color = color
		p.Material = material
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = model
		return p
	end
	local stone = Color3.fromRGB(128, 122, 112)
	-- фундамент уходит в землю: на склоне арка не висит в воздухе
	part(Vector3.new(12, 2, 4), CFrame.new(0, -0.6, 0), stone, Enum.Material.Cobblestone)
	part(Vector3.new(1.8, 11, 1.8), CFrame.new(-4.6, 5.5, 0), stone, Enum.Material.Cobblestone)
	part(Vector3.new(1.8, 11, 1.8), CFrame.new(4.6, 5.5, 0), stone, Enum.Material.Cobblestone)
	part(Vector3.new(11.6, 1.8, 2.2), CFrame.new(0, 11.6, 0), stone, Enum.Material.Cobblestone)
	-- флажок цвета игрока над аркой
	part(Vector3.new(0.3, 4, 0.3), CFrame.new(0, 14.4, 0), Color3.fromRGB(80, 60, 40), Enum.Material.Wood)
	local flag = part(Vector3.new(2.6, 1.6, 0.1), CFrame.new(1.4, 15.6, 0), Color3.fromRGB(60, 100, 210), Enum.Material.Fabric)
	flag.CanCollide = false
	local veil = part(Vector3.new(7.4, 10, 0.3), CFrame.new(0, 5.3, 0), Color3.fromRGB(120, 180, 255), Enum.Material.Neon)
	veil.Transparency = 0.55
	veil.CanCollide = false
	veil.CastShadow = false

	local sign = Instance.new("BillboardGui")
	sign.Size = UDim2.fromOffset(200, 34)
	sign.StudsOffset = Vector3.new(0, 9, 0)
	sign.MaxDistance = 120
	sign.Parent = veil
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.3
	label.Text = "Мой замок"
	label.Parent = sign

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "HomeBasePrompt"
	prompt.ActionText = "Войти"
	prompt.ObjectText = "Мой замок"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = veil
	prompt.Triggered:Connect(function(player)
		if not HomeBase.isNear(player, veil) then
			return
		end
		HomeBase.openPicker(player) -- сначала выбор: какой замок поставить, или зайти к другому игроку
	end)
	model.Parent = workspace
end

task.spawn(function()
	while not Visuals.worldBuilt do
		task.wait(0.5)
	end
	-- в комнате матча (отдельный сервер одного боя) арки «Моя база» нет: на базу ходят из лобби
	if not require(script.Parent:WaitForChild("Rooms")).isMatchServer() then
		buildLobbyArch()
	end
end)
