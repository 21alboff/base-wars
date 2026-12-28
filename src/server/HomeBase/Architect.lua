-- ModuleScript "Architect" -> ServerScriptService.Server.HomeBase
-- Стол архитектора в главной башне и облики зданий замка. Стол ставит Furnish (модель ArchitectDesk), здесь его кнопка.
-- Какие варианты стоят, сервер пишет в атрибуты домов: Look = "Kingdom_Tavern", LookFacade и LookInterior = true.
-- Сами варианты рисует клиент (LookDraw), модели ему кладёт LookStock. Гости видят то же, что хозяин.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Looks = require(Shared:WaitForChild("BuildingLooks"))
local Server = script.Parent and script.Parent.Parent
local Profiles = require(Server:WaitForChild("Profiles"))
local Heroes = require(Server:WaitForChild("Heroes"))
local HDModels = require(Server:WaitForChild("Visuals"):WaitForChild("HDModels"))
local LobbyHD = require(Server.Visuals:WaitForChild("LobbyHD"))
local LookStock = require(Server:WaitForChild("HomeBase"):WaitForChild("LookStock"))

local Architect = {}

local ATTR = { facade = "LookFacade", interior = "LookInterior" }

-- Записать в дома выбранные хозяином варианты
function Architect.refresh(b)
	local data = Profiles.get(b.owner)
	for _, house in ipairs(b.houses or {}) do
		local building = string.match(house:GetAttribute("Look"), "_(%a+)$")
		for part, attr in pairs(ATTR) do
			local on = data ~= nil and Looks.isOn(data, Looks.id(part, b.race, building))
			house:SetAttribute(attr, on or nil)
		end
	end
end

function Architect.build(b, api)
	LookStock.open(b.race)
	b.houses = {}
	local desk = nil
	for _, d in ipairs(b.model:GetDescendants()) do
		if d:IsA("Model") and type(d:GetAttribute("Look")) == "string" then
			table.insert(b.houses, d)
			-- сколько деталей в доме и в комнате: карточка редактора ждёт, пока они доедут все (LookDraw.sample)
			for _, name in ipairs({ "HD", "Interior" }) do
				local m, n = d:FindFirstChild(name), 0
				for _, p in ipairs(m and m:GetDescendants() or {}) do
					n += p:IsA("BasePart") and 1 or 0
				end
				d:SetAttribute(name .. "Parts", n)
			end
		elseif d.Name == "ArchitectDesk" then
			desk = d
		end
	end
	Architect.refresh(b)
	-- облик купили в лавке или в редакторе, который уже закрыли: дом меняется сразу и для гостей (LobbyShopServer)
	local bought = b.owner:GetAttributeChangedSignal("LookBought"):Connect(function()
		Architect.refresh(b)
	end)
	b.model.Destroying:Connect(function()
		bought:Disconnect()
	end)
	local handle = desk and desk:FindFirstChild("Handle")
	if not handle then
		return -- главная башня из простых деталей, без зала: стола нет
	end
	b.architect = handle
	task.spawn(function() -- стол из простых деталей сменит модель, когда она загрузится
		if HDModels.fetch("Desk_Architect") and desk:IsDescendantOf(workspace) then
			LobbyHD.apply(desk)
		end
	end)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ArchitectPrompt"
	prompt.ActionText = "Открыть чертежи"
	prompt.ObjectText = "Стол архитектора"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = handle
	prompt.Triggered:Connect(function(player)
		if not api.stands(player, b, handle) then
			return
		elseif player ~= b.owner then
			Heroes.notify(player, "Облики зданий меняет хозяин замка.")
			return
		end
		api.popup(player, "architect")
	end)
end

-- Хозяин выбрал вариант в редакторе: arg = { id, on }. Менять можно только здания замка, в котором он стоит
function Architect.choose(player, b, arg, settled)
	if not b or b.owner ~= player or type(arg) ~= "table" then
		return
	end
	local id, on = arg[1], arg[2] == true
	local _, race = Looks.parse(id)
	if race ~= b.race or not settled(player) then
		return
	end
	local ok, why = Profiles.update(player, function(data)
		return Looks.choose(data, id, on)
	end)
	if not ok and why then
		Heroes.notify(player, why)
	end
	Architect.refresh(b)
end

return Architect
