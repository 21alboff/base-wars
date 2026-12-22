-- Script "HomeBaseServer" -> ServerScriptService.Server
-- Запускает свою базу игрока (вся логика в модуле Server.HomeBase) и вешает кнопку «Войти»
-- на портал «Мой замок» площади лобби (сам портал строит Visuals/LobbyCastle). Там же ставит гоблина-управляющего.

local Server = script.Parent
local HomeBase = require(Server:WaitForChild("HomeBase"))
local Visuals = require(Server:WaitForChild("Visuals"))

local function wirePortal()
	local veil = Visuals.lobbyPortal("home")
	if not veil then
		warn("Своя база: на площади лобби нет портала «Мой замок»")
		return
	end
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
end

task.spawn(function()
	while not Visuals.worldBuilt do
		task.wait(0.5)
	end
	-- в комнате матча (отдельный сервер одного боя) портал «Мой замок» не работает: на базу ходят из лобби
	if not require(script.Parent:WaitForChild("Rooms")).isMatchServer() then
		wirePortal()
		local castle = workspace:FindFirstChild("LobbyCastle")
		if castle then
			local QuestGoblin = require(Server:WaitForChild("Visuals"):WaitForChild("QuestGoblin"))
			local ok, err = pcall(QuestGoblin.build, castle)
			if not ok then
				warn("Гоблин-управляющий: " .. tostring(err))
			end
		end
	end
end)
