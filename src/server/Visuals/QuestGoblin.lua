-- ModuleScript "QuestGoblin" -> Visuals
-- Гоблин-управляющий замками на площади лобби: стоит рядом с кассой и даёт ключи от своего замка (Shared.HomeQuest).
-- Ставит его HomeBaseServer. Второй такой же ждёт на пристани своего замка и принимает работу (Homes.steward). Оживляет GoblinLife (модель Seller), «!» и разговор рисует HomeQuestUI.

local Visuals = script.Parent
local Kit = require(Visuals:WaitForChild("Kit"))
local LobbyCastle = require(Visuals:WaitForChild("LobbyCastle"))
local LobbyCity = require(Visuals:WaitForChild("LobbyCity"))

local QuestGoblin = {}

local M = Kit.Mat
local rgb = Color3.fromRGB
-- Место между кассой и кругом «2 на 2»: занято не больше 5 стадов от середины, дальше начинается круг режима
local DEG, R = 20, 50
local TALL = 9.5 -- как у ростовщика в кассе
local MODELS = { "Folk_Steward", "Goblin_Steward", "Goblin_Banker", "Goblin_Merchant" } -- первая, которая загрузилась

function QuestGoblin.frame()
	local c = LobbyCastle.CENTER
	local x, z = LobbyCity.polar(DEG, R)
	return CFrame.lookAt(c + Vector3.new(x, 0, z), c)
end

-- Гоблин из деталей с кнопкой. home — он стоит на пристани своего замка: без коврика, кнопка про сдачу работы
local function body(frame, home)
	local model = Instance.new("Model")
	model.Name = "QuestGoblin"
	local k = Kit.new(model, frame)
	if not home then
		Kit.noShadow(k.tube(9.4, 0.2, 0, 0.34, 0, rgb(196, 150, 84), M.Fabric))
		Kit.noShadow(k.tube(8.6, 0.24, 0, 0.35, 0, rgb(34, 52, 104), M.Fabric))
	end
	-- сундучок с ключами и стопка договоров
	Kit.solid(k.box(2.2, 1.5, 1.5, 3.1, 1.2, 0.6, rgb(120, 78, 44), M.Wood))
	Kit.noShadow(k.box(2.3, 0.3, 1.6, 3.1, 2, 0.6, rgb(214, 170, 80), M.Metal))
	for i = 0, 2 do
		Kit.noShadow(k.box(1.1, 0.16, 0.8, 3.1, 2.25 + i * 0.17, 0.6, rgb(236, 222, 184), M.Fabric, 0, i * 14, 0))
	end
	-- опорная деталь: её оси берёт GoblinLife, на ней кнопка разговора
	local counter = Kit.newPart(model, Vector3.new(1, 1, 1), frame * CFrame.new(0, 0.5, -0.75), rgb(255, 255, 255))
	counter.Name = "Counter"
	counter.Transparency = 1
	counter.CastShadow = false
	local block = Kit.solid(Kit.newPart(model, Vector3.new(2.4, 7, 2), frame * CFrame.new(0, 3.5, 0), rgb(255, 255, 255)))
	block.Name = "Block"
	block.Transparency = 1
	block.CastShadow = false
	-- гоблин из деталей, пока не загрузилась модель
	local skin, coat = rgb(110, 160, 70), rgb(34, 52, 104)
	for _, p in ipairs({
		k.box(2.4, 4, 1.7, 0, 2.6, 0, coat, M.Fabric),
		k.box(2.2, 2, 2, 0, 5.7, 0, skin),
		k.box(1.7, 0.4, 0.5, -1.7, 6, 0, skin, nil, 0, 0, 20),
		k.box(1.7, 0.4, 0.5, 1.7, 6, 0, skin, nil, 0, 0, -20),
		k.box(0.5, 0.5, 1, 0, 5.5, -1.3, skin),
	}) do
		p.Name = "SellerPart"
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = home and "QuestReport" or "QuestTalk"
	prompt.ActionText = "Поговорить"
	prompt.ObjectText = "Гоблин-управляющий замками"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = counter
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	return model
end

-- Меняет детали на модель со скелетом, если она загрузилась
local function dress(model, frame)
	local HDModels = require(Visuals:WaitForChild("HDModels"))
	for _, name in ipairs(MODELS) do
		local ok, seller = pcall(HDModels.fitNamed, name, frame * CFrame.new(0, 0.45, 0), { TALL, TALL, TALL }, model)
		if ok and seller then
			for _, d in ipairs(model:GetChildren()) do
				if d.Name == "SellerPart" then
					d:Destroy()
				end
			end
			seller.Name = "Seller"
			break
		end
	end
end

-- На пристани своего замка: к этому времени модели уже загружены
function QuestGoblin.place(parent, frame)
	local model = body(frame, true)
	model.Parent = parent
	dress(model, frame)
	return model
end

function QuestGoblin.build(castle)
	local frame = QuestGoblin.frame()
	local model = body(frame, false)
	model.Parent = castle

	-- картинки на модели гоблинов надевает LobbyHD.apply, его зовёт LobbyServer: ждём, пока встанет ростовщик
	for _ = 1, 30 do
		local bank = castle:FindFirstChild("GoblinBank")
		if not bank or bank:FindFirstChild("Seller") then
			break
		end
		task.wait(0.5)
	end
	dress(model, frame)
	return model
end

return QuestGoblin
