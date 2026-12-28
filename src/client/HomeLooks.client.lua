-- LocalScript "HomeLooks" -> StarterPlayerScripts.Client
-- Показывает облики зданий замка, которые поставил хозяин: сервер пишет LookFacade и LookInterior в атрибуты домов
-- (Server.HomeBase.Architect), рисует LookDraw. Интерьер рисуется только вблизи. Пока открыт редактор, домом, на который
-- он смотрит, управляет он сам (атрибут LookEditing).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local LookDraw = require(script.Parent:WaitForChild("LookDraw"))

local player = Players.LocalPlayer
local ROOM_NEAR, ROOM_FAR = 60, 80 -- ближе комната рисуется, дальше убирается: у порога отделка не мигает
local pieces = setmetatable({}, { __mode = "k" }) -- дом -> сколько в нём было деталей, когда рисовали

local function update(house, at)
	if house:GetAttribute("LookEditing") then
		pieces[house] = nil
		return
	end
	local look = house:GetAttribute("Look")
	local frame = house:GetAttribute("LookFrame")
	local far = typeof(frame) == "CFrame" and (frame.Position - at).Magnitude or math.huge
	local near = far < (LookDraw.now(house, "interior") and ROOM_FAR or ROOM_NEAR)
	local facade = house:GetAttribute("LookFacade") and look or nil
	local interior = near and house:GetAttribute("LookInterior") and look or nil
	-- детали дома приезжают с сервера не разом: приехали новые — перекрашиваем заново
	if facade or interior then
		local n = 0
		for _, name in ipairs({ "HD", "Interior" }) do
			local m = house:FindFirstChild(name)
			n += m and #m:GetDescendants() or 0
		end
		if pieces[house] and pieces[house] ~= n then
			LookDraw.set(house, "facade", nil)
			LookDraw.set(house, "interior", nil)
		end
		pieces[house] = n
	end
	LookDraw.set(house, "facade", facade)
	LookDraw.set(house, "interior", interior)
end

CollectionService:GetInstanceRemovedSignal("LookHouse"):Connect(function(house)
	pieces[house] = nil
	LookDraw.forget(house)
end)

while true do
	local root = player:GetAttribute("InHomeBase") and player.Character and player.Character.PrimaryPart
	if root then
		for _, house in ipairs(CollectionService:GetTagged("LookHouse")) do
			update(house, root.Position)
		end
	end
	task.wait(1)
end
